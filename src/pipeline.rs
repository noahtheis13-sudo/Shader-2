use crate::config::Config;
use crate::cull::{count_visible, cull_chunks, diff_masks, occlusion_cull};
use crate::frustum::build_frustum_planes;
use crate::stats::RollingStats;
use std::time::Instant;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct CullStats {
    pub total: u32,
    pub frustum_visible: u32,
    pub occlusion_visible: u32,
    pub frustum_delta: u32,
    pub occlusion_delta: u32,
}

pub struct Pipeline {
    config: Config,
    prev_frustum: i64,
    prev_occlusion: i64,
    tick_ms: RollingStats,
    visible_ratio: RollingStats,
}

#[allow(clippy::too_many_arguments)]
impl Pipeline {
    pub fn new(config: Config) -> Self {
        Pipeline {
            config,
            prev_frustum: 0,
            prev_occlusion: 0,
            tick_ms: RollingStats::new(),
            visible_ratio: RollingStats::new(),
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
            occlusion_cull(
                heightmap, hm_width, hm_depth, hm_min_x, hm_min_z, cam_x, cam_y, cam_z, &xs, &zs,
            )
        } else {
            frustum_mask
        };

        let stats = CullStats {
            total: chunks.len() as u32,
            frustum_visible: count_visible(frustum_mask),
            occlusion_visible: count_visible(occlusion_mask),
            frustum_delta: count_visible(diff_masks(self.prev_frustum, frustum_mask)),
            occlusion_delta: count_visible(diff_masks(self.prev_occlusion, occlusion_mask)),
        };
        self.prev_frustum = frustum_mask;
        self.prev_occlusion = occlusion_mask;
        stats
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn flat_world(size: usize) -> Vec<i32> {
        vec![64i32; size * size]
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
