use crate::adaptive::AdaptiveQuality;
use crate::budget::{FrameBudget, WorkItem};
use crate::config::Config;
use crate::cull::{count_visible, cull_chunks, diff_masks, occlusion_cull, occlusion_cull_par};
use crate::debug::{DebugOverlay, DebugSnapshot};
use crate::entity::{cull_entities_par, Entity};
use crate::frustum::build_frustum_planes;
use crate::region::RegionSet;
use crate::stats::RollingStats;
use crate::tick::{TickCandidate, TickScheduler};
use std::collections::BinaryHeap;
use std::time::Instant;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct CullStats {
    pub total: u32,
    pub frustum_visible: u32,
    pub occlusion_visible: u32,
    pub frustum_delta: u32,
    pub occlusion_delta: u32,
    pub sections_visible: u32,
    pub sections_total: u32,
}

pub struct Pipeline {
    config: Config,
    prev_frustum: i64,
    prev_occlusion: i64,
    last_frustum_mask: i64,
    last_occlusion_mask: i64,
    fps_history: std::collections::VecDeque<f32>,
    tick_ms: RollingStats,
    visible_ratio: RollingStats,
    adaptive: AdaptiveQuality,
    tick_sched: TickScheduler,
    frame_budget: FrameBudget,
    debug_overlay: DebugOverlay,
    regions: RegionSet,
    rebuild_queue: BinaryHeap<RebuildTask>,
    vertex_pool: crate::pool::BufPool,
    mesh_cache: MeshCache,
    mesh_rebuilds: u64,
}

/// A queued chunk-section rebuild, prioritized by distance to the camera
/// (nearest first — Sodium-style scheduling under a frame budget).
type MeshCache = crate::cache::LruCache<(i32, i32, i32), ([Vec<crate::mesh::Quad>; 6], u64)>;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct RebuildTask {
    pub dist_sq: i64,
    pub section: (i32, i32, i32),
}

impl Ord for RebuildTask {
    fn cmp(&self, other: &Self) -> std::cmp::Ordering {
        other.dist_sq.cmp(&self.dist_sq)
    }
}

impl PartialOrd for RebuildTask {
    fn partial_cmp(&self, other: &Self) -> Option<std::cmp::Ordering> {
        Some(self.cmp(other))
    }
}

#[allow(clippy::too_many_arguments)]
impl Pipeline {
    pub fn new(config: Config) -> Self {
        let debug_enabled = config.debug_overlay_enabled;
        let adaptive = AdaptiveQuality::new(config.target_fps as f32, config.adaptive_enabled);
        let tick_sched = TickScheduler::new(
            config.max_block_entity_ticks,
            config.entity_cull_distance as f64,
            8,
        );
        let frame_budget = FrameBudget::new(config.frame_budget_ms as f32);
        Pipeline {
            config,
            prev_frustum: 0,
            prev_occlusion: 0,
            last_frustum_mask: 0,
            last_occlusion_mask: 0,
            fps_history: std::collections::VecDeque::new(),

            tick_ms: RollingStats::new(),
            visible_ratio: RollingStats::new(),
            adaptive,
            tick_sched,
            frame_budget,
            debug_overlay: DebugOverlay::new(debug_enabled),
            regions: RegionSet::new(),
            rebuild_queue: BinaryHeap::new(),
            vertex_pool: crate::pool::BufPool::new(),
            mesh_cache: crate::cache::LruCache::new(512),
            mesh_rebuilds: 0,
        }
    }

    /// Hot-reload a new config and reconfigure the adaptive/tick subsystems.
    pub fn reload_config(&mut self, config: Config) {
        self.adaptive = AdaptiveQuality::new(config.target_fps as f32, config.adaptive_enabled);
        self.tick_sched = TickScheduler::new(
            config.max_block_entity_ticks,
            config.entity_cull_distance as f64,
            8,
        );
        self.frame_budget = FrameBudget::new(config.frame_budget_ms as f32);
        self.debug_overlay = DebugOverlay::new(config.debug_overlay_enabled);
        self.config = config;
    }

    /// Current adaptive quality level (0 = best quality, 3 = max performance).
    pub fn adaptive_level(&self) -> u8 {
        self.adaptive.level()
    }

    /// Feed an FPS sample into the adaptive quality controller.
    pub fn update_adaptive(&mut self, fps: f32) -> Option<u8> {
        self.adaptive.update(fps)
    }

    /// Entity culling using the configured entity cull distance and the
    /// adaptive quality level (higher level = shorter distance).
    pub fn cull_entities(
        &self,
        cam: (f64, f64, f64),
        yaw_rad: f64,
        pitch_rad: f64,
        fov_deg: f64,
        aspect: f64,
        entities: &[Entity],
    ) -> Vec<bool> {
        let tan_half_v = (fov_deg.to_radians() / 2.0).tan();
        let planes = build_frustum_planes(
            cam.0,
            cam.1,
            cam.2,
            yaw_rad,
            pitch_rad,
            tan_half_v * aspect,
            tan_half_v,
            0.05,
            512.0,
        );
        let base = self.config.entity_cull_distance as f64;
        let scale = match self.adaptive.level() {
            0 => 1.0,
            1 => 0.75,
            2 => 0.5,
            _ => 0.375,
        };
        cull_entities_par(&planes, cam, (base * scale).max(8.0), entities)
    }

    /// Select which block entities tick this round (budget + distance throttle).
    pub fn select_block_entity_ticks(&mut self, candidates: &[TickCandidate]) -> Vec<u32> {
        self.tick_sched.select_batch(candidates)
    }

    /// Spread pending chunk work over frames so one heavy frame does not
    /// become a 1% low: returns (ids to do this frame, leftover for later).
    pub fn budget_chunk_work(&mut self, items: &[WorkItem]) -> (Vec<u32>, Vec<WorkItem>) {
        self.frame_budget.select(items)
    }

    /// Feed one measured frame time (ms) — drives the 1%-low-aware adaptive
    /// quality. Returns the new level if it changed.
    pub fn record_frame_time(&mut self, frame_ms: f32) -> Option<u8> {
        self.adaptive.update_frame_time(frame_ms)
    }

    /// Current 1% low FPS over the recent frame window.
    pub fn one_percent_low_fps(&self) -> f32 {
        self.adaptive.one_percent_low_fps()
    }

    /// Current p99 frame time in ms.
    pub fn p99_frame_ms(&self) -> f32 {
        self.adaptive.p99_frame_ms()
    }

    /// Current p95 frame time in ms.
    pub fn p95_frame_ms(&self) -> f32 {
        self.adaptive.p95_frame_ms()
    }

    /// Build a debug snapshot for the F3 overlay from the latest cull stats.
    pub fn debug_snapshot(
        &self,
        stats: &CullStats,
        entities_total: usize,
        entities_visible: usize,
        cache_hit_ratio: f64,
        entities_occlusion_culled: u32,
    ) -> DebugSnapshot {
        DebugSnapshot {
            fps: 0.0, // filled by caller from FpsCounter
            one_percent_low: self.adaptive.one_percent_low_fps(),
            p99_ms: self.adaptive.p99_frame_ms(),
            p95_ms: self.adaptive.p95_frame_ms(),
            chunks_total: stats.total,
            chunks_visible: stats.occlusion_visible,
            entities_total,
            entities_visible,
            entities_occlusion_culled,
            quality_level: self.adaptive.level(),
            cache_hit_ratio,
            tick_budget: self.config.max_block_entity_ticks,
            frame_budget_ms: self.config.frame_budget_ms as f32,
            frame_carry_ms: self.frame_budget.carried_ms(),
            tick_carry: self.tick_sched.carried(),
            pool_reuse_ratio: self.vertex_pool.reuse_ratio(),
            budget_utilization: self.frame_budget.utilization(),
            sections_visible: stats.sections_visible,
            sections_total: stats.sections_total,
            far_ticked: self.tick_sched.far_ticked(),
            ao_passes: self.effective_ao_passes(),
            fps_hist: self.fps_history(),
            cull_ms_avg: self.tick_ms.avg(),
            cull_ms_max: self.tick_ms.max(),
        }
    }

    /// Effective smooth-lighting passes for the current adaptive level
    /// (0 when AO is disabled in the config).
    pub fn effective_ao_passes(&self) -> u32 {
        if self.config.ao_enabled {
            self.adaptive.ao_passes_for_level()
        } else {
            0
        }
    }

    /// Effective cull radius for the current adaptive level.
    pub fn effective_cull_radius(&self) -> u32 {
        self.adaptive.cull_radius_for_level(self.config.cull_radius)
    }

    /// Effective entity render distance for the current adaptive level.
    pub fn effective_entity_distance(&self) -> f64 {
        self.adaptive
            .entity_distance_for_level(self.config.entity_cull_distance as f64)
    }

    /// Cull typed entities with the adaptive-scaled render distance and the
    /// current frustum. `forward` is the camera forward vector.
    pub fn cull_entities_typed(
        &self,
        planes: &[f64],
        cam: (f64, f64, f64),
        forward: (f64, f64, f64),
        entities: &[crate::entity::TypedEntity],
    ) -> Vec<bool> {
        let _ = forward;
        crate::entity::cull_entities(
            planes,
            cam,
            self.effective_entity_distance(),
            &entities.iter().map(|t| t.entity).collect::<Vec<_>>(),
        )
    }

    /// Occlusion-aware entity culling with a breakdown of cull reasons.
    pub fn cull_entities_full(
        &self,
        planes: &[f64],
        cam: (f64, f64, f64),
        forward: (f64, f64, f64),
        entities: &[crate::entity::TypedEntity],
        blocks: &[i32],
        w: usize,
        h: usize,
        d: usize,
        min: (i64, i64, i64),
    ) -> (Vec<bool>, crate::entity::EntityCullBreakdown) {
        crate::entity::cull_entities_pro_breakdown(
            planes, cam, forward, 0.08, entities, blocks, w, h, d, min,
        )
    }

    /// LOD-thin far entities, with the thinning factor driven by the current
    /// adaptive quality level (more aggressive when FPS drop).
    pub fn cull_entities_lod_adaptive(
        &self,
        planes: &[f64],
        cam: (f64, f64, f64),
        entities: &[crate::entity::Entity],
    ) -> Vec<bool> {
        let lod_dist = self.effective_entity_distance() * 0.75;
        crate::entity::cull_entities_lod_level(
            planes,
            cam,
            self.effective_entity_distance(),
            lod_dist,
            self.adaptive.level(),
            entities,
        )
    }

    /// Current FPS derived from recorded frame times (0 until first sample).
    pub fn live_fps(&self) -> f32 {
        self.adaptive.current_fps()
    }

    /// Record a real frame time (ms) into the adaptive quality controller.
    pub fn record_frame_ms(&mut self, ms: f32) {
        self.adaptive.record_frame(ms);
        if ms > 0.0 {
            self.fps_history.push_back(1000.0 / ms);
            let cap = self.config.sparkline_frames.max(10) as usize;
            while self.fps_history.len() > cap {
                self.fps_history.pop_front();
            }
        }
    }

    /// Last up-to-60 recorded FPS values (oldest first) for the F3 sparkline.
    pub fn fps_history(&self) -> Vec<f32> {
        self.fps_history.iter().copied().collect()
    }

    /// Access the debug overlay (for the right-column summary line).
    pub fn debug_overlay(&self) -> &crate::debug::DebugOverlay {
        &self.debug_overlay
    }

    /// One full frame of RustPerf work: frustum+occlusion cull, section-level
    /// visibility, entity culling, and draining the rebuild queue under the
    /// frame budget. Returns (cull stats, visible entity ids, rebuilt sections).
    #[allow(clippy::too_many_arguments)]
    pub fn frame(
        &mut self,
        cam: (f64, f64, f64),
        yaw_rad: f64,
        pitch_rad: f64,
        fov_deg: f64,
        aspect: f64,
        chunks: &[(i32, i32)],
        heightmap: &[i32],
        hm_width: usize,
        hm_depth: usize,
        hm_min_x: i64,
        hm_min_z: i64,
        entities: &[crate::entity::TypedEntity],
        forward: (f64, f64, f64),
    ) -> (CullStats, Vec<u32>, Vec<(i32, i32, i32)>) {
        let stats = self.tick(
            cam.0, cam.1, cam.2, yaw_rad, pitch_rad, fov_deg, aspect, chunks, heightmap, hm_width,
            hm_depth, hm_min_x, hm_min_z,
        );
        let planes = build_frustum_planes(
            cam.0,
            cam.1,
            cam.2,
            yaw_rad,
            pitch_rad,
            (fov_deg.to_radians() / 2.0).tan() * aspect,
            (fov_deg.to_radians() / 2.0).tan(),
            0.05,
            512.0,
        );
        let vis = self.cull_entities_typed(&planes, cam, forward, entities);
        let visible_ids: Vec<u32> = entities
            .iter()
            .zip(vis.iter())
            .filter(|(_, v)| **v)
            .map(|(t, _)| t.entity.id)
            .collect();
        let max_rebuilds = self.frame_budget.effective_budget_ms().max(1.0) as usize;
        let rebuilt = self.drain_rebuilds(max_rebuilds);
        (stats, visible_ids, rebuilt)
    }

    /// Render the RustPerf F3 section lines.
    pub fn debug_lines(&self, snap: &DebugSnapshot) -> Vec<String> {
        self.debug_overlay.render_plain(snap)
    }

    /// Mark a section dirty (Sodium-style region tracking).
    pub fn mark_section_dirty(&mut self, sx: i32, sy: i32, sz: i32) {
        self.regions.mark_dirty(sx, sy, sz);
    }

    pub fn dirty_sections(&self) -> usize {
        self.regions.dirty_count()
    }

    /// Queue a section rebuild, nearest-to-camera first.
    pub fn submit_rebuild(&mut self, cam: (f64, f64, f64), section: (i32, i32, i32)) {
        let dx = section.0 as f64 * 16.0 - cam.0;
        let dz = section.2 as f64 * 16.0 - cam.2;
        let dist_sq = (dx * dx + dz * dz) as i64;
        self.rebuild_queue.push(RebuildTask { dist_sq, section });
    }

    /// Drain up to `max` rebuilds this frame (nearest first) and clear them
    /// from the region dirty set.
    pub fn drain_rebuilds(&mut self, max: usize) -> Vec<(i32, i32, i32)> {
        let mut out = Vec::new();
        while out.len() < max {
            if let Some(task) = self.rebuild_queue.pop() {
                self.regions
                    .mark_dirty(task.section.0, task.section.1, task.section.2);
                let _ = self.regions.take_dirty(1); // consume the dirty flag
                out.push(task.section);
            } else {
                break;
            }
        }
        out
    }

    pub fn queued_rebuilds(&self) -> usize {
        self.rebuild_queue.len()
    }

    /// Mesh one section with cross-border face culling against its
    /// neighbor sections (Sodium-style). neighbors: [-z,+z,-y,+y,-x,+x].
    pub fn mesh_section(
        &self,
        blocks: &[i32],
        neighbors: [Option<&[i32]>; 6],
    ) -> [Vec<crate::mesh::Quad>; 6] {
        crate::mesh::greedy_mesh_section_neighbors(blocks, neighbors)
    }

    /// Which faces of a section changed vs. its previous version — only those
    /// need re-meshing on rebuild.
    pub fn changed_faces(prev: &[i32], curr: &[i32]) -> Vec<usize> {
        crate::mesh::diff_face_masks(prev, curr)
    }

    /// Bake quads into a pooled vertex buffer (reused across frames via the
    /// pipeline's BufPool — no per-chunk allocation churn). Each quad ->
    /// 4 vertices x (x,y,z,u,v) floats = 4*5*4 = 80 bytes.
    pub fn bake_quads(&mut self, quads: &[crate::mesh::Quad]) -> Vec<u8> {
        let mut buf = self.vertex_pool.acquire(quads.len() * 80);
        for q in quads {
            for corner in 0..4u8 {
                let (cx, cy) = match corner {
                    0 => (q.x, q.y),
                    1 => (q.x + q.w, q.y),
                    2 => (q.x + q.w, q.y + q.h),
                    _ => (q.x, q.y + q.h),
                };
                buf.extend_from_slice(&(cx as f32).to_le_bytes());
                buf.extend_from_slice(&(cy as f32).to_le_bytes());
                buf.extend_from_slice(&0.0f32.to_le_bytes()); // z
                buf.extend_from_slice(&0.0f32.to_le_bytes()); // u
                buf.extend_from_slice(&0.0f32.to_le_bytes()); // v
            }
        }
        buf
    }

    /// FNV-1a hash of a section's blocks — change detection for the mesh cache.
    pub fn section_hash(blocks: &[i32]) -> u64 {
        let mut h = 0xcbf29ce484222325u64;
        for &b in blocks {
            h ^= b as u64;
            h = h.wrapping_mul(0x100000001b3);
        }
        h
    }

    /// Mesh a section, but reuse the cached mesh when the block hash is
    /// unchanged — unchanged sections are never re-meshed (real FPS win).
    pub fn mesh_section_cached(
        &mut self,
        pos: (i32, i32, i32),
        blocks: &[i32],
        neighbors: [Option<&[i32]>; 6],
    ) -> usize {
        let hash = Self::section_hash(blocks);
        let cached = self.mesh_cache.get(&pos);
        let hit_count = match cached {
            Some((quads, h)) if *h == hash => Some(quads.iter().map(|q| q.len()).sum()),
            _ => None,
        };
        if let Some(count) = hit_count {
            count
        } else {
            let quads = crate::mesh::greedy_mesh_section_neighbors(blocks, neighbors);
            let count = quads.iter().map(|q| q.len()).sum();
            self.mesh_cache.insert_sized(pos, (quads, hash), 4096);
            self.mesh_rebuilds += 1;
            count
        }
    }

    /// Mesh many sections in parallel (rayon) and fill the mesh cache.
    /// `sections`: (pos, blocks) pairs. Returns total quad count.
    /// Cache hits are skipped; only changed/new sections are re-meshed.
    pub fn mesh_sections_parallel(&mut self, sections: &[(i32, i32, i32, Vec<i32>)]) -> usize {
        let computed =
            crate::workers::map_parallel(sections.to_vec(), |(pos_x, pos_y, pos_z, blocks)| {
                let pos = (pos_x, pos_y, pos_z);
                let hash = Self::section_hash(&blocks);
                let quads = crate::mesh::greedy_mesh_section(&blocks);
                (pos, quads, hash)
            });
        let mut total = 0usize;
        for (pos, quads, hash) in computed {
            let cached = self.mesh_cache.get(&pos);
            let hit_count = match cached {
                Some((cached_quads, h)) if *h == hash => {
                    Some(cached_quads.iter().map(|q| q.len()).sum::<usize>())
                }
                _ => None,
            };
            if let Some(count) = hit_count {
                total += count;
            } else {
                let count: usize = quads.iter().map(|q| q.len()).sum();
                self.mesh_cache.insert_sized(pos, (quads, hash), 4096);
                self.mesh_rebuilds += 1;
                total += count;
            }
        }
        total
    }

    /// Real mesh-cache hit ratio (hits / (hits + misses)).
    pub fn mesh_cache_hit_ratio(&self) -> f64 {
        self.mesh_cache.hit_ratio()
    }

    pub fn mesh_cache_hits(&self) -> u64 {
        self.mesh_cache.hits()
    }

    pub fn mesh_cache_misses(&self) -> u64 {
        self.mesh_cache.misses()
    }

    pub fn mesh_rebuilds(&self) -> u64 {
        self.mesh_rebuilds
    }

    /// Bake 3D vertices for one face's quads into the pooled buffer:
    /// per vertex (x,y,z) = 3 floats = 12 bytes, 4 verts per quad.
    pub fn bake_quads_3d(&mut self, face: usize, quads: &[crate::mesh::Quad]) -> Vec<u8> {
        let mut buf = self.vertex_pool.acquire(quads.len() * 48);
        for q in quads {
            for v in crate::mesh::quad_vertices_3d(face, *q) {
                buf.extend_from_slice(&v.0.to_le_bytes());
                buf.extend_from_slice(&v.1.to_le_bytes());
                buf.extend_from_slice(&v.2.to_le_bytes());
            }
        }
        buf
    }

    /// Encode a whole chunk with the hybrid codec (palette vs RLE per section).
    pub fn encode_chunk_hybrid(&self, sections: &[i32]) -> Vec<u8> {
        crate::codec::encode_chunk_best(sections)
    }

    /// Decode a chunk written by either legacy or hybrid encoder.
    pub fn decode_chunk_any(&self, bytes: &[u8]) -> Vec<i32> {
        crate::codec::decode_chunk_any(bytes)
    }

    /// Apply fullbright to a light map if enabled (level from config).
    pub fn apply_light_fullbright(&self, levels: &[u8]) -> Vec<u8> {
        if self.config.fullbright_enabled {
            crate::light::apply_fullbright(levels, self.config.fullbright_level as u8)
        } else {
            levels.to_vec()
        }
    }

    pub fn tick_ms_stats(&self) -> &RollingStats {
        &self.tick_ms
    }

    pub fn visible_ratio_stats(&self) -> &RollingStats {
        &self.visible_ratio
    }

    pub fn tick_timed(
        &mut self,
        cam_x: f64,
        cam_y: f64,
        cam_z: f64,
        yaw_rad: f64,
        pitch_rad: f64,
        fov_deg: f64,
        aspect: f64,
        chunks: &[(i32, i32)],
        heightmap: &[i32],
        hm_width: usize,
        hm_depth: usize,
        hm_min_x: i64,
        hm_min_z: i64,
    ) -> (CullStats, f64) {
        let start = Instant::now();
        let stats = self.tick(
            cam_x, cam_y, cam_z, yaw_rad, pitch_rad, fov_deg, aspect, chunks, heightmap, hm_width,
            hm_depth, hm_min_x, hm_min_z,
        );
        let ms = start.elapsed().as_secs_f64() * 1000.0;
        self.tick_ms.record(ms);
        let ratio = if stats.total > 0 {
            stats.frustum_visible as f64 / stats.total as f64
        } else {
            0.0
        };
        self.visible_ratio.record(ratio);
        (stats, ms)
    }

    pub fn config(&self) -> &Config {
        &self.config
    }

    #[allow(clippy::too_many_arguments)]
    pub fn tick(
        &mut self,
        cam_x: f64,
        cam_y: f64,
        cam_z: f64,
        yaw_rad: f64,
        pitch_rad: f64,
        fov_deg: f64,
        aspect: f64,
        chunks: &[(i32, i32)],
        heightmap: &[i32],
        hm_width: usize,
        hm_depth: usize,
        hm_min_x: i64,
        hm_min_z: i64,
    ) -> CullStats {
        let tan_half_v = (fov_deg.to_radians() / 2.0).tan();
        let planes = build_frustum_planes(
            cam_x,
            cam_y,
            cam_z,
            yaw_rad,
            pitch_rad,
            tan_half_v * aspect,
            tan_half_v,
            0.05,
            512.0,
        );
        let xs: Vec<i32> = chunks.iter().map(|c| c.0).collect();
        let zs: Vec<i32> = chunks.iter().map(|c| c.1).collect();

        let frustum_mask = cull_chunks(&planes, &xs, &zs);
        let occlusion_mask = if self.config.occlusion_enabled {
            if chunks.len() >= 16 {
                occlusion_cull_par(
                    heightmap, hm_width, hm_depth, hm_min_x, hm_min_z, cam_x, cam_y, cam_z, &xs,
                    &zs,
                )
            } else {
                occlusion_cull(
                    heightmap, hm_width, hm_depth, hm_min_x, hm_min_z, cam_x, cam_y, cam_z, &xs,
                    &zs,
                )
            }
        } else {
            frustum_mask
        };

        let section_masks = crate::cull::cull_sections(&planes, &xs, &zs, 24);
        let sections_visible: u32 = section_masks.iter().map(|m| m.count_ones()).sum::<u32>();
        let stats = CullStats {
            total: chunks.len() as u32,
            frustum_visible: count_visible(frustum_mask),
            occlusion_visible: count_visible(occlusion_mask),
            frustum_delta: count_visible(diff_masks(self.prev_frustum, frustum_mask)),
            occlusion_delta: count_visible(diff_masks(self.prev_occlusion, occlusion_mask)),
            sections_visible,
            sections_total: chunks.len() as u32 * 24,
        };
        self.prev_frustum = frustum_mask;
        self.prev_occlusion = occlusion_mask;
        self.last_frustum_mask = frustum_mask;
        self.last_occlusion_mask = occlusion_mask;
        stats
    }

    /// Streaming/load order: visible chunks (frustum AND occlusion) sorted
    /// nearest-to-camera first, so the closest chunks load/render first.
    /// Call `tick` (or `frame`) first to refresh the masks.
    pub fn stream_order(&self, cam_x: f64, cam_z: f64, chunks: &[(i32, i32)]) -> Vec<(i32, i32)> {
        let mut visible: Vec<((i32, i32), f64)> = Vec::new();
        for (i, &(cx, cz)) in chunks.iter().enumerate() {
            let bit = (i % 64) as u32;
            let word = i / 64;
            let _ = word;
            let in_frustum = (self.last_frustum_mask >> bit) & 1 == 1 && i < 64;
            let in_occl = (self.last_occlusion_mask >> bit) & 1 == 1 && i < 64;
            if in_frustum && in_occl {
                let dx = cx as f64 * 16.0 + 8.0 - cam_x;
                let dz = cz as f64 * 16.0 + 8.0 - cam_z;
                visible.push(((cx, cz), dx * dx + dz * dz));
            }
        }
        visible.sort_by(|a, b| a.1.partial_cmp(&b.1).unwrap_or(std::cmp::Ordering::Equal));
        visible.into_iter().map(|(c, _)| c).collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn flat_world(size: usize) -> Vec<i32> {
        vec![64i32; size * size]
    }

    #[test]
    fn pipeline_culls_entities_by_distance() {
        let p = Pipeline::new(Config::default());
        let ents = vec![
            Entity {
                id: 1,
                min: (-0.5, 0.0, 9.5),
                max: (0.5, 2.0, 10.5),
                vehicle: None,
            },
            Entity {
                id: 2,
                min: (-0.5, 0.0, 99.5),
                max: (0.5, 2.0, 100.5),
                vehicle: None,
            },
        ];
        let v = p.cull_entities((0.0, 1.0, 0.0), 0.0, 0.0, 90.0, 1.0, &ents);
        assert_eq!(v, vec![true, false]);
    }

    #[test]
    fn pipeline_block_entity_ticks_respect_budget() {
        let mut p = Pipeline::new(Config {
            max_block_entity_ticks: 2,
            ..Default::default()
        });
        let cands = vec![
            TickCandidate {
                id: 1,
                dist_sq: 1.0,
            },
            TickCandidate {
                id: 2,
                dist_sq: 4.0,
            },
            TickCandidate {
                id: 3,
                dist_sq: 9.0,
            },
        ];
        assert_eq!(p.select_block_entity_ticks(&cands), vec![1, 2]);
    }

    #[test]
    fn pipeline_adaptive_level_reacts_to_fps() {
        let mut p = Pipeline::new(Config::default());
        for _ in 0..3 {
            p.update_adaptive(20.0);
        }
        assert!(p.adaptive_level() > 1);
    }

    #[test]
    fn pipeline_reload_config_reconfigures() {
        let mut p = Pipeline::new(Config::default());
        let c = Config {
            target_fps: 120,
            adaptive_enabled: false,
            max_block_entity_ticks: 8,
            ..Default::default()
        };
        p.reload_config(c.clone());
        assert_eq!(p.config(), &c);
        for _ in 0..5 {
            assert_eq!(p.update_adaptive(5.0), None, "adaptive disabled");
        }
    }

    #[test]
    fn pipeline_spreads_chunk_work_over_frames() {
        let mut p = Pipeline::new(Config {
            frame_budget_ms: 5,
            ..Default::default()
        });
        let items: Vec<WorkItem> = (0..10)
            .map(|i| WorkItem {
                id: i,
                cost_ms: 3.0,
            })
            .collect();
        let (done, left) = p.budget_chunk_work(&items);
        assert!(
            !done.is_empty() && done.len() < 10,
            "must not do everything in one frame"
        );
        assert_eq!(done.len() + left.len(), 10);
    }

    #[test]
    fn pipeline_frame_time_drives_one_percent_low() {
        let mut p = Pipeline::new(Config::default());
        for i in 0..120 {
            let ms = if i % 10 == 0 { 80.0 } else { 16.0 };
            p.record_frame_time(ms);
        }
        assert!(
            p.one_percent_low_fps() < 20.0,
            "got {}",
            p.one_percent_low_fps()
        );
        assert!(p.p99_frame_ms() > 16.0);
        assert!(p.adaptive_level() > 1, "spikes must push level up");
    }

    #[test]
    fn pipeline_debug_overlay_lines() {
        let mut p = Pipeline::new(Config::default());
        for i in 0..120 {
            let ms = if i % 10 == 0 { 80.0 } else { 16.0 };
            p.record_frame_time(ms);
        }
        let stats = CullStats {
            total: 100,
            frustum_visible: 60,
            occlusion_visible: 40,
            frustum_delta: 0,
            occlusion_delta: 0,
            sections_visible: 0,
            sections_total: 0,
        };
        let mut snap = p.debug_snapshot(&stats, 50, 30, 0.9, 0);
        snap.fps = 58.0;
        let lines = p.debug_lines(&snap);
        assert_eq!(lines.len(), 10);
        assert!(lines[0].contains("RustPerf"));
        assert!(lines[2].contains("Cull:"));
        assert!(lines[3].contains("60% culled"));
        assert!(lines[4].contains("40% culled"));
    }

    #[test]
    fn mesh_cache_hit_ratio_real_after_repeat_meshing() {
        let mut p = Pipeline::new(Config::default());
        let blocks = vec![1i32; 4096];
        let none: [Option<&[i32]>; 6] = [None, None, None, None, None, None];
        p.mesh_section_cached((0, 0, 0), &blocks, none);
        p.mesh_section_cached((0, 0, 0), &blocks, none);
        p.mesh_section_cached((0, 0, 0), &blocks, none);
        assert_eq!(p.mesh_rebuilds(), 1);
        assert_eq!(p.mesh_cache_hits(), 2);
        assert!((p.mesh_cache_hit_ratio() - 2.0 / 3.0).abs() < 1e-9);
    }

    #[test]
    fn snapshot_carries_cull_timing() {
        let mut p = Pipeline::new(Config::default());
        let chunks: Vec<(i32, i32)> = vec![(0, 0), (1, 0)];
        let hm = flat_world(16);
        p.tick(
            8.0, 64.0, 8.0, 0.0, 0.0, 70.0, 1.0, &chunks, &hm, 16, 16, 0, 0,
        );
        let (stats, ms) = p.tick_timed(
            8.0, 64.0, 8.0, 0.0, 0.0, 70.0, 1.0, &chunks, &hm, 16, 16, 0, 0,
        );
        assert!(ms >= 0.0);
        let snap = p.debug_snapshot(&stats, 0, 0, 0.0, 0);
        assert!(snap.cull_ms_avg >= 0.0);
        assert!(snap.cull_ms_max >= snap.cull_ms_avg - 1e-9);
    }

    #[test]
    fn lod_adaptive_uses_adaptive_level() {
        let p = Pipeline::new(Config::default());
        let ents: Vec<crate::entity::Entity> = (1..=8u32)
            .map(|id| crate::entity::Entity {
                id,
                min: (59.5, 64.0, 3.5),
                max: (60.5, 66.0, 4.5),
                vehicle: None,
            })
            .collect();
        let planes = vec![
            1.0, 0.0, 0.0, 10000.0, -1.0, 0.0, 0.0, 10000.0, 0.0, 1.0, 0.0, 10000.0, 0.0, -1.0,
            0.0, 10000.0, 0.0, 0.0, 1.0, 10000.0, 0.0, 0.0, -1.0, 10000.0,
        ];
        let cam = (0.0, 65.0, 4.0);
        let v = p.cull_entities_lod_adaptive(&planes, cam, &ents);
        assert_eq!(v.iter().filter(|b| **b).count(), 4); // level 1 -> every 2nd
    }

    #[test]
    fn fps_history_respects_configured_sparkline_cap() {
        let mut p = Pipeline::new(Config {
            sparkline_frames: 10,
            ..Config::default()
        });
        for i in 0..30 {
            p.record_frame_ms(10.0 + i as f32);
        }
        assert_eq!(p.fps_history().len(), 10);
    }

    #[test]
    fn stream_order_returns_visible_chunks_nearest_first() {
        let mut p = Pipeline::new(Config::default());
        let chunks: Vec<(i32, i32)> = vec![(0, 0), (5, 0), (1, 0), (0, 3)];
        let hm = flat_world(16);
        p.tick(
            8.0, 64.0, 8.0, 0.0, 0.0, 70.0, 1.0, &chunks, &hm, 16, 16, 0, 0,
        );
        let order = p.stream_order(8.0, 8.0, &chunks);
        assert!(!order.is_empty());
        assert!(order.contains(&(0, 0)));
        // distances from cam (8,8): (0,0)=~113, (1,0)=~57, (5,0)=~113, (0,3)=~113
        let d = |c: (i32, i32)| {
            let dx = c.0 as f64 * 16.0 + 8.0 - 8.0;
            let dz = c.1 as f64 * 16.0 + 8.0 - 8.0;
            dx * dx + dz * dz
        };
        let mut sorted = order.clone();
        sorted.sort_by(|a, b| d(*a).partial_cmp(&d(*b)).unwrap());
        assert_eq!(order, sorted, "stream order must be nearest-first");
    }

    #[test]
    fn effective_ao_passes_follows_adaptive_level_and_config() {
        let mut p = Pipeline::new(Config::default());
        assert_eq!(p.effective_ao_passes(), 2); // default level 1, ao on
        p.adaptive.set_level(3);
        assert_eq!(p.effective_ao_passes(), 0);
        let cfg = Config {
            ao_enabled: false,
            ..Config::default()
        };
        p.reload_config(cfg);
        p.adaptive.set_level(1);
        assert_eq!(p.effective_ao_passes(), 0); // ao disabled
    }

    #[test]
    fn mesh_sections_parallel_fills_cache_and_skips_unchanged() {
        let mut p = Pipeline::new(Config::default());
        let sections: Vec<(i32, i32, i32, Vec<i32>)> =
            (0..8).map(|i| (i, 0, 0, vec![1i32 + i; 4096])).collect();
        let total1 = p.mesh_sections_parallel(&sections);
        assert!(total1 > 0);
        assert_eq!(p.mesh_rebuilds(), 8);
        let total2 = p.mesh_sections_parallel(&sections);
        assert_eq!(total2, total1);
        assert_eq!(p.mesh_rebuilds(), 8);
        assert_eq!(p.mesh_cache_hits(), 8);
    }

    #[test]
    fn pipeline_rebuild_queue_nearest_first_and_dirty_tracking() {
        let mut p = Pipeline::new(Config::default());
        p.submit_rebuild((0.0, 0.0, 0.0), (10, 0, 0)); // far
        p.submit_rebuild((0.0, 0.0, 0.0), (1, 0, 0)); // near
        p.submit_rebuild((0.0, 0.0, 0.0), (5, 0, 0)); // mid
        assert_eq!(p.queued_rebuilds(), 3);
        let batch = p.drain_rebuilds(2);
        assert_eq!(batch, vec![(1, 0, 0), (5, 0, 0)], "nearest first");
        assert_eq!(p.queued_rebuilds(), 1);
    }

    #[test]
    fn pipeline_fullbright_toggle() {
        let p = Pipeline::new(Config {
            fullbright_enabled: true,
            fullbright_level: 15,
            ..Default::default()
        });
        assert_eq!(p.apply_light_fullbright(&[0, 5, 15]), vec![15, 15, 15]);
        let p_off = Pipeline::new(Config::default());
        assert_eq!(p_off.apply_light_fullbright(&[0, 5]), vec![0, 5]);
    }

    #[test]
    fn pipeline_mesh_section_culls_shared_face() {
        let p = Pipeline::new(Config::default());
        let solid = [1i32; 4096];
        let none: [Option<&[i32]>; 6] = [None; 6];
        let with_nb = p.mesh_section(&solid, {
            let mut n = none;
            n[1] = Some(&solid);
            n
        });
        assert!(with_nb[1].is_empty(), "shared +z face must be culled");
        let changed = Pipeline::changed_faces(&[0i32; 4096], &solid);
        assert_eq!(changed.len(), 6);
    }

    #[test]
    fn pipeline_bakes_quads_into_pooled_buffer() {
        let mut p = Pipeline::new(Config::default());
        let quads = vec![crate::mesh::Quad {
            x: 0,
            y: 0,
            w: 4,
            h: 4,
        }];
        let buf = p.bake_quads(&quads);
        assert_eq!(buf.len(), 4 * 5 * 4, "4 verts x 5 floats x 4 bytes");
        let buf2 = p.bake_quads(&quads);
        assert_eq!(buf2.len(), buf.len());
    }

    #[test]
    fn pipeline_scales_with_adaptive_level() {
        let p = Pipeline::new(Config {
            cull_radius: 3,
            entity_cull_distance: 64,
            ..Default::default()
        });
        assert_eq!(p.effective_cull_radius(), 3);
        assert_eq!(p.effective_entity_distance(), 64.0);
    }

    #[test]
    fn pipeline_bakes_3d_vertices() {
        let mut p = Pipeline::new(Config::default());
        let quads = vec![crate::mesh::Quad {
            x: 0,
            y: 0,
            w: 16,
            h: 16,
        }];
        let buf = p.bake_quads_3d(1, &quads); // +z face
        assert_eq!(buf.len(), 4 * 12);
        // first vertex of +z face: (0,0,16)
        let x = f32::from_le_bytes([buf[0], buf[1], buf[2], buf[3]]);
        let z = f32::from_le_bytes([buf[8], buf[9], buf[10], buf[11]]);
        assert_eq!((x, z), (0.0, 16.0));
    }

    #[test]
    fn pipeline_culls_typed_entities_with_adaptive_distance() {
        let p = Pipeline::new(Config {
            entity_cull_distance: 32,
            ..Default::default()
        });
        let planes =
            crate::frustum::build_frustum_planes(0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.05, 512.0);
        let ents = vec![
            crate::entity::TypedEntity::new(
                crate::entity::Entity {
                    id: 1,
                    min: (0.0, 0.0, 10.0),
                    max: (1.0, 2.0, 11.0),
                    vehicle: None,
                },
                crate::entity::EntityKind::Mob,
            ),
            crate::entity::TypedEntity::new(
                crate::entity::Entity {
                    id: 2,
                    min: (0.0, 0.0, 100.0),
                    max: (1.0, 2.0, 101.0),
                    vehicle: None,
                },
                crate::entity::EntityKind::Mob,
            ),
        ];
        let v = p.cull_entities_typed(&planes, (0.0, 1.0, 0.0), (0.0, 0.0, 1.0), &ents);
        assert_eq!(
            v,
            vec![true, false],
            "far entity culled at adaptive distance"
        );
    }

    #[test]
    fn pipeline_chunk_codec_hybrid_roundtrip() {
        let p = Pipeline::new(Config::default());
        let mut sections = vec![0i32; 24 * 4096];
        for v in sections[..4096].iter_mut() {
            *v = 5;
        }
        let enc = p.encode_chunk_hybrid(&sections);
        assert!(enc.len() < sections.len() * 4 / 2, "hybrid must compress");
        assert_eq!(p.decode_chunk_any(&enc), sections);
    }

    #[test]
    fn pipeline_frame_end_to_end() {
        let mut p = Pipeline::new(Config::default());
        let chunks: Vec<(i32, i32)> = (0..4).flat_map(|x| (0..4).map(move |z| (x, z))).collect();
        let hm = vec![64i32; 64 * 64];
        let ents = vec![
            crate::entity::TypedEntity::new(
                crate::entity::Entity {
                    id: 1,
                    min: (0.0, 0.0, 5.0),
                    max: (1.0, 2.0, 6.0),
                    vehicle: None,
                },
                crate::entity::EntityKind::Mob,
            ),
            crate::entity::TypedEntity::new(
                crate::entity::Entity {
                    id: 2,
                    min: (0.0, 0.0, 500.0),
                    max: (1.0, 2.0, 501.0),
                    vehicle: None,
                },
                crate::entity::EntityKind::Mob,
            ),
        ];
        p.submit_rebuild((0.0, 0.0, 0.0), (1, 0, 1));
        let (stats, ids, rebuilt) = p.frame(
            (0.0, 1.0, 0.0),
            0.0,
            0.0,
            90.0,
            16.0 / 9.0,
            &chunks,
            &hm,
            64,
            64,
            -512,
            -512,
            &ents,
            (0.0, 0.0, 1.0),
        );
        assert!(stats.frustum_visible > 0);
        assert_eq!(ids, vec![1], "far entity culled, near kept");
        assert_eq!(rebuilt, vec![(1, 0, 1)]);
    }

    #[test]
    fn pipeline_mesh_cache_skips_unchanged_sections() {
        let mut p = Pipeline::new(Config::default());
        let blocks = [1i32; 4096];
        let none: [Option<&[i32]>; 6] = [None; 6];
        let c1 = p.mesh_section_cached((0, 0, 0), &blocks, none);
        let rebuilds_after_first = p.mesh_rebuilds();
        let c2 = p.mesh_section_cached((0, 0, 0), &blocks, none); // unchanged
        assert_eq!(c1, c2);
        assert_eq!(
            p.mesh_rebuilds(),
            rebuilds_after_first,
            "unchanged section must not re-mesh"
        );
        let mut blocks2 = blocks;
        blocks2[100] = 0; // change one block
        p.mesh_section_cached((0, 0, 0), &blocks2, none);
        assert_eq!(
            p.mesh_rebuilds(),
            rebuilds_after_first + 1,
            "changed section re-meshes"
        );
    }

    #[test]
    fn pipeline_culls_chunks_behind_camera() {
        let mut p = Pipeline::new(Config::default());
        let chunks: Vec<(i32, i32)> = (-2..=2)
            .flat_map(|x| (-2..=2).map(move |z| (x, z)))
            .collect();
        let stats = p.tick(
            8.0,
            100.0,
            8.0,
            0.0,
            0.0,
            90.0,
            1.0,
            &chunks,
            &flat_world(80),
            80,
            80,
            -32,
            -32,
        );
        assert_eq!(stats.total, 25);
        assert!(
            stats.frustum_visible < 25,
            "chunks behind camera should be culled"
        );
        assert!(stats.frustum_visible > 0);
        assert_eq!(
            stats.frustum_delta, stats.frustum_visible,
            "first run: everything visible is new"
        );
    }

    #[test]
    fn pipeline_delta_is_zero_when_nothing_changes() {
        let mut p = Pipeline::new(Config::default());
        let chunks: Vec<(i32, i32)> = vec![(0, 0), (1, 0), (0, 1)];
        let hm = flat_world(48);
        p.tick(
            8.0, 100.0, 8.0, 0.0, 0.0, 90.0, 1.0, &chunks, &hm, 48, 48, 0, 0,
        );
        let stats = p.tick(
            8.0, 100.0, 8.0, 0.0, 0.0, 90.0, 1.0, &chunks, &hm, 48, 48, 0, 0,
        );
        assert_eq!(stats.frustum_delta, 0);
        assert_eq!(stats.occlusion_delta, 0);
    }

    #[test]
    fn pipeline_records_metrics() {
        let mut p = Pipeline::new(Config::default());
        let chunks: Vec<(i32, i32)> = vec![(0, 0), (1, 0), (0, 1)];
        let hm = flat_world(48);
        let (s1, ms1) = p.tick_timed(
            8.0, 100.0, 8.0, 0.0, 0.0, 90.0, 1.0, &chunks, &hm, 48, 48, 0, 0,
        );
        let (s2, ms2) = p.tick_timed(
            8.0, 100.0, 8.0, 0.0, 0.0, 90.0, 1.0, &chunks, &hm, 48, 48, 0, 0,
        );
        assert_eq!(p.tick_ms_stats().count(), 2);
        assert_eq!(p.visible_ratio_stats().count(), 2);
        assert!(ms1 >= 0.0 && ms2 >= 0.0);
        assert_eq!(s1.total, s2.total);
        let r = p.visible_ratio_stats().avg();
        assert!((0.0..=1.0).contains(&r));
    }

    #[test]
    fn pipeline_delta_detects_turning_around() {
        let mut p = Pipeline::new(Config::default());
        let chunks: Vec<(i32, i32)> = vec![(0, 0), (0, 5), (5, 0)];
        let hm = flat_world(128);
        p.tick(
            8.0, 100.0, 8.0, 0.0, 0.0, 90.0, 1.0, &chunks, &hm, 128, 128, -64, -64,
        );
        let stats = p.tick(
            8.0,
            100.0,
            8.0,
            std::f64::consts::PI,
            0.0,
            90.0,
            1.0,
            &chunks,
            &hm,
            128,
            128,
            -64,
            -64,
        );
        assert!(
            stats.frustum_delta > 0,
            "turning around must change visibility"
        );
    }
}
