pub const PLANE_COUNT: usize = 6;
pub const PLANE_FLOATS: usize = 4;
pub const CHUNK_SIZE: f64 = 16.0;
pub const WORLD_MIN_Y: f64 = -64.0;
pub const WORLD_MAX_Y: f64 = 320.0;
pub const MAX_CHUNKS: usize = 64;

/// Frustum test with cheap bounding-sphere early-out before the 6 plane tests.
pub fn chunk_visible_sphere_first(planes: &[f64], chunk_x: i32, chunk_z: i32) -> bool {
    // chunk center + radius of the 16x16x256 column bounding sphere
    let cx = chunk_x as f64 * CHUNK_SIZE + 8.0;
    let cz = chunk_z as f64 * CHUNK_SIZE + 8.0;
    let cy = 128.0;
    let r = (8.0f64 * 8.0 * 2.0 + 128.0 * 128.0).sqrt();
    for p in planes.as_chunks::<PLANE_FLOATS>().0 {
        let d = p[0] * cx + p[1] * cy + p[2] * cz + p[3];
        if d < -r {
            return false; // sphere fully outside -> chunk invisible
        }
    }
    true
}

pub fn cull_chunks(planes: &[f64], chunk_x: &[i32], chunk_z: &[i32]) -> i64 {
    if planes.len() < PLANE_COUNT * PLANE_FLOATS
        || chunk_x.is_empty()
        || chunk_x.len() != chunk_z.len()
        || chunk_x.len() > MAX_CHUNKS
    {
        return 0;
    }
    let parsed = parse_planes(planes);
    let mut mask: i64 = 0;
    for i in 0..chunk_x.len() {
        let min_x = chunk_x[i] as f64 * CHUNK_SIZE;
        let max_x = min_x + CHUNK_SIZE;
        let min_z = chunk_z[i] as f64 * CHUNK_SIZE;
        let max_z = min_z + CHUNK_SIZE;
        if aabb_visible_parsed(&parsed, min_x, max_x, min_z, max_z) {
            mask |= 1 << i;
        }
    }
    mask
}

#[inline]
fn parse_planes(planes: &[f64]) -> [(f64, f64, f64, f64); PLANE_COUNT] {
    let mut out = [(0.0, 0.0, 0.0, 0.0); PLANE_COUNT];
    for (p, slot) in out.iter_mut().enumerate() {
        let b = p * PLANE_FLOATS;
        *slot = (planes[b], planes[b + 1], planes[b + 2], planes[b + 3]);
    }
    out
}

#[inline(always)]
fn aabb_visible_parsed(
    planes: &[(f64, f64, f64, f64); PLANE_COUNT],
    min_x: f64,
    max_x: f64,
    min_z: f64,
    max_z: f64,
) -> bool {
    for &(nx, ny, nz, d) in planes.iter() {
        let px = if nx >= 0.0 { max_x } else { min_x };
        let py = if ny >= 0.0 { WORLD_MAX_Y } else { WORLD_MIN_Y };
        let pz = if nz >= 0.0 { max_z } else { min_z };
        if nx * px + ny * py + nz * pz + d < 0.0 {
            return false;
        }
    }
    true
}

#[allow(clippy::too_many_arguments)]
pub fn occlusion_cull(
    heightmap: &[i32],
    width: usize,
    depth: usize,
    min_x: i64,
    min_z: i64,
    cam_x: f64,
    cam_y: f64,
    cam_z: f64,
    chunk_x: &[i32],
    chunk_z: &[i32],
) -> i64 {
    if width == 0
        || depth == 0
        || heightmap.len() != width * depth
        || chunk_x.len() != chunk_z.len()
        || chunk_x.len() > MAX_CHUNKS
    {
        return 0;
    }
    let mut mask: i64 = 0;
    for i in 0..chunk_x.len() {
        let cx = chunk_x[i] as f64 * CHUNK_SIZE + 8.0;
        let cz = chunk_z[i] as f64 * CHUNK_SIZE + 8.0;
        if chunk_visible_by_horizon(
            heightmap, width, depth, min_x, min_z, cam_x, cam_y, cam_z, cx, cz,
        ) {
            mask |= 1 << i;
        }
    }
    mask
}

/// Parallel variant of [`occlusion_cull`] (rayon over chunks).
/// Identical results.
#[allow(clippy::too_many_arguments)]
pub fn occlusion_cull_par(
    heightmap: &[i32],
    width: usize,
    depth: usize,
    min_x: i64,
    min_z: i64,
    cam_x: f64,
    cam_y: f64,
    cam_z: f64,
    chunk_x: &[i32],
    chunk_z: &[i32],
) -> i64 {
    use rayon::prelude::*;
    if width == 0
        || depth == 0
        || heightmap.len() != width * depth
        || chunk_x.len() != chunk_z.len()
        || chunk_x.len() > MAX_CHUNKS
    {
        return 0;
    }
    chunk_x
        .par_iter()
        .zip(chunk_z.par_iter())
        .enumerate()
        .map(|(i, (&cx, &cz))| {
            let ccx = cx as f64 * CHUNK_SIZE + 8.0;
            let ccz = cz as f64 * CHUNK_SIZE + 8.0;
            if chunk_visible_by_horizon(
                heightmap, width, depth, min_x, min_z, cam_x, cam_y, cam_z, ccx, ccz,
            ) {
                1i64 << i
            } else {
                0
            }
        })
        .reduce(|| 0i64, |a, b| a | b)
}

/// Section-level frustum culling: tests each 16³ section AABB (granularer
/// than per-chunk — Sodium cullt auf Section-Ebene). Returns a bitmask over
/// sections (chunk-major: section i = chunk (i/256) face cell (i%256)).
pub fn cull_sections(
    planes: &[f64],
    chunk_x: &[i32],
    chunk_z: &[i32],
    sections_per_chunk: usize,
) -> Vec<u64> {
    let s = sections_per_chunk.max(1);
    chunk_x
        .iter()
        .zip(chunk_z.iter())
        .map(|(&cx, &cz)| {
            let mut mask = 0u64;
            for sy in 0..s.min(MAX_CHUNKS) {
                let min = (
                    cx as f64 * CHUNK_SIZE,
                    sy as f64 * 16.0,
                    cz as f64 * CHUNK_SIZE,
                );
                let max = (min.0 + 16.0, min.1 + 16.0, min.2 + 16.0);
                if crate::frustum::aabb_visible_3d(planes, min, max) {
                    mask |= 1u64 << sy;
                }
            }
            mask
        })
        .collect()
}

pub fn diff_masks(prev: i64, curr: i64) -> i64 {
    prev ^ curr
}

pub fn count_visible(mask: i64) -> u32 {
    mask.count_ones()
}

pub fn cull_chunks_par(planes: &[f64], chunk_x: &[i32], chunk_z: &[i32]) -> i64 {
    use rayon::prelude::*;
    if planes.len() < PLANE_COUNT * PLANE_FLOATS
        || chunk_x.is_empty()
        || chunk_x.len() != chunk_z.len()
        || chunk_x.len() > MAX_CHUNKS
    {
        return 0;
    }
    let parsed = parse_planes(planes);
    chunk_x
        .par_iter()
        .zip(chunk_z.par_iter())
        .enumerate()
        .map(|(i, (&cx, &cz))| {
            let min_x = cx as f64 * CHUNK_SIZE;
            let max_x = min_x + CHUNK_SIZE;
            let min_z = cz as f64 * CHUNK_SIZE;
            let max_z = min_z + CHUNK_SIZE;
            if aabb_visible_parsed(&parsed, min_x, max_x, min_z, max_z) {
                1i64 << i
            } else {
                0
            }
        })
        .reduce(|| 0i64, |acc, b| acc | b)
}

#[cfg(test)]
pub fn aabb_visible_for_test(
    planes: &[f64],
    min_x: f64,
    max_x: f64,
    min_z: f64,
    max_z: f64,
) -> bool {
    aabb_visible_parsed(&parse_planes(planes), min_x, max_x, min_z, max_z)
}

#[allow(clippy::too_many_arguments)]
fn chunk_visible_by_horizon(
    hm: &[i32],
    w: usize,
    d: usize,
    min_x: i64,
    min_z: i64,
    cam_x: f64,
    cam_y: f64,
    cam_z: f64,
    chunk_cx: f64,
    chunk_cz: f64,
) -> bool {
    let dx = chunk_cx - cam_x;
    let dz = chunk_cz - cam_z;
    let dist = (dx * dx + dz * dz).sqrt();
    if dist < 1.0 {
        return true;
    }

    let ccx = chunk_cx.floor() as i64 - min_x;
    let ccz = chunk_cz.floor() as i64 - min_z;
    let chunk_top = if ccx >= 0 && ccz >= 0 && (ccx as usize) < w && (ccz as usize) < d {
        hm[ccx as usize + ccz as usize * w] as f64 + 2.0
    } else {
        WORLD_MAX_Y
    };
    let chunk_angle = (chunk_top - cam_y) / dist;

    let mut max_occluder = f64::NEG_INFINITY;
    const STEPS: usize = 24;
    for k in 1..=STEPS {
        let t = k as f64 / STEPS as f64;
        let d_here = dist * t;
        if d_here > dist - 8.0 {
            break;
        }
        let px = cam_x + dx * t;
        let pz = cam_z + dz * t;
        let ix = px.floor() as i64 - min_x;
        let iz = pz.floor() as i64 - min_z;
        if ix >= 0 && iz >= 0 && (ix as usize) < w && (iz as usize) < d {
            let h = hm[ix as usize + iz as usize * w] as f64;
            if d_here > 0.5 {
                let angle = (h - cam_y) / d_here;
                if angle > max_occluder {
                    max_occluder = angle;
                    if max_occluder > chunk_angle {
                        return false;
                    }
                }
            }
        }
    }

    chunk_angle >= max_occluder
}

#[cfg(test)]
mod tests {
    use super::*;

    fn planes_90deg() -> Vec<f64> {
        let s = std::f64::consts::FRAC_1_SQRT_2;
        vec![
            0.0, 0.0, 1.0, -0.05, 0.0, 0.0, -1.0, 512.0, s, 0.0, s, 0.0, -s, 0.0, s, 0.0, 0.0, s,
            s, 0.0, 0.0, -s, s, 0.0,
        ]
    }

    #[test]
    fn chunk_in_front_is_visible() {
        let p = planes_90deg();
        assert!(aabb_visible_for_test(&p, 0.0, 16.0, 0.0, 16.0));
    }

    #[test]
    fn chunk_behind_camera_is_culled() {
        let p = planes_90deg();
        assert!(!aabb_visible_for_test(&p, 0.0, 16.0, -160.0, -144.0));
    }

    #[test]
    fn chunk_beyond_far_plane_is_culled() {
        let p = planes_90deg();
        assert!(!aabb_visible_for_test(&p, 0.0, 16.0, 600.0, 616.0));
    }

    #[test]
    fn cull_chunks_bitmask() {
        let p = planes_90deg();
        let mask = cull_chunks(&p, &[0, 0], &[0, -10]);
        assert_eq!(mask, 0b01);
    }

    #[test]
    fn occlusion_flat_world_all_visible() {
        let (w, d) = (32usize, 32usize);
        let hm = vec![0i32; w * d];
        for cx in [0.0f64, 16.0, 32.0] {
            for cz in [0.0f64, 16.0] {
                assert!(chunk_visible_by_horizon(
                    &hm,
                    w,
                    d,
                    0,
                    0,
                    8.0,
                    100.0,
                    8.0,
                    cx + 8.0,
                    cz + 8.0
                ));
            }
        }
    }

    #[test]
    fn occlusion_wall_hides_far_chunk() {
        let (w, d) = (64usize, 64usize);
        let mut hm = vec![0i32; w * d];
        for x in 32..36 {
            for z in 0..d {
                hm[x + z * w] = 200;
            }
        }
        assert!(chunk_visible_by_horizon(
            &hm, w, d, -32, -32, -24.0, 100.0, 8.0, -8.0, 8.0
        ));
        assert!(!chunk_visible_by_horizon(
            &hm, w, d, -32, -32, -24.0, 100.0, 8.0, 8.0, 8.0
        ));
    }

    #[test]
    fn diff_masks_finds_changed_bits() {
        assert_eq!(diff_masks(0b1010, 0b1010), 0);
        assert_eq!(diff_masks(0b1010, 0b0110), 0b1100);
        assert_eq!(diff_masks(-1, 0), -1);
    }

    #[test]
    fn parallel_cull_matches_serial() {
        let p = planes_90deg();
        let xs: Vec<i32> = (0..25).map(|i| (i % 5) - 2).collect();
        let zs: Vec<i32> = (0..25).map(|i| (i / 5) - 2).collect();
        assert_eq!(cull_chunks(&p, &xs, &zs), cull_chunks_par(&p, &xs, &zs));
    }

    #[test]
    fn count_visible_works() {
        assert_eq!(count_visible(0b1011), 3);
        assert_eq!(count_visible(-1), 64);
    }
}

pub fn cull_points(planes: &[f64], points: &[(f64, f64, f64)]) -> i64 {
    if planes.len() < PLANE_COUNT * PLANE_FLOATS || points.is_empty() || points.len() > MAX_CHUNKS {
        return 0;
    }
    let parsed = parse_planes(planes);
    let mut mask: i64 = 0;
    for (i, &(x, y, z)) in points.iter().enumerate() {
        let mut visible = true;
        for &(nx, ny, nz, d) in parsed.iter() {
            if nx * x + ny * y + nz * z + d < 0.0 {
                visible = false;
                break;
            }
        }
        if visible {
            mask |= 1 << i;
        }
    }
    mask
}

#[cfg(test)]
mod point_tests {
    use super::*;
    use crate::frustum::build_frustum_planes;

    #[test]
    fn cull_points_filters_behind_camera() {
        let planes = build_frustum_planes(0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.05, 512.0);
        let pts = vec![(0.0, 0.0, 10.0), (0.0, 0.0, -10.0), (100.0, 0.0, 10.0)];
        let mask = cull_points(&planes, &pts);
        assert_eq!(mask, 0b001);
    }
}

use crate::bitset::BitSet;

pub fn cull_chunks_wide(planes: &[f64], chunk_x: &[i32], chunk_z: &[i32]) -> BitSet {
    let mut out = BitSet::with_capacity(chunk_x.len());
    if planes.len() < PLANE_COUNT * PLANE_FLOATS || chunk_x.len() != chunk_z.len() {
        return out;
    }
    let parsed = parse_planes(planes);
    for (i, (&cx, &cz)) in chunk_x.iter().zip(chunk_z.iter()).enumerate() {
        let min_x = cx as f64 * CHUNK_SIZE;
        let max_x = min_x + CHUNK_SIZE;
        let min_z = cz as f64 * CHUNK_SIZE;
        let max_z = min_z + CHUNK_SIZE;
        if aabb_visible_parsed(&parsed, min_x, max_x, min_z, max_z) {
            out.set(i);
        }
    }
    out
}

#[cfg(test)]
mod wide_tests {
    use super::*;
    use crate::frustum::build_frustum_planes;

    #[test]
    fn wide_cull_handles_thousands_of_chunks() {
        let planes = build_frustum_planes(0.0, 100.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.05, 512.0);
        let xs: Vec<i32> = (-32..32).collect();
        let zs: Vec<i32> = (-32..32).collect();
        let mut all_x = Vec::new();
        let mut all_z = Vec::new();
        for &x in &xs {
            for &z in &zs {
                all_x.push(x);
                all_z.push(z);
            }
        }
        let mask = cull_chunks_wide(&planes, &all_x, &all_z);
        assert!(mask.count() > 0);
        assert!(
            mask.count() < all_x.len() as u32,
            "some chunks must be culled"
        );
    }
}

pub fn cull_aabbs(
    planes: &[f64],
    boxes: &[(f64, f64, f64, f64, f64, f64)],
) -> crate::bitset::BitSet {
    let mut out = crate::bitset::BitSet::with_capacity(boxes.len());
    if planes.len() < PLANE_COUNT * PLANE_FLOATS {
        return out;
    }
    let parsed = parse_planes(planes);
    for (i, &(min_x, min_y, min_z, max_x, max_y, max_z)) in boxes.iter().enumerate() {
        if aabb_visible_parsed(&parsed, min_x, max_x, min_z, max_z)
            && aabb_y_visible(&parsed, min_y, max_y)
        {
            out.set(i);
        }
    }
    out
}

fn aabb_y_visible(planes: &[(f64, f64, f64, f64); PLANE_COUNT], min_y: f64, max_y: f64) -> bool {
    for &(nx, ny, nz, d) in planes.iter() {
        let py = if ny >= 0.0 { max_y } else { min_y };
        if ny * py + d < 0.0 && nx == 0.0 && nz == 0.0 {
            return false;
        }
    }
    true
}

#[cfg(test)]
mod aabb_tests {
    use super::*;
    use crate::frustum::build_frustum_planes;

    #[test]
    fn cull_aabbs_filters_entities() {
        let planes = build_frustum_planes(0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.05, 512.0);
        let boxes = vec![
            (0.0, 0.0, 10.0, 2.0, 2.0, 12.0),
            (0.0, 0.0, -10.0, 2.0, 2.0, -8.0),
        ];
        let mask = cull_aabbs(&planes, &boxes);
        assert!(mask.get(0));
        assert!(!mask.get(1));
    }
}

#[cfg(test)]
mod sphere_tests {
    use super::*;
    use crate::frustum::build_frustum_planes;

    #[test]
    fn sphere_early_out_matches_plane_test() {
        let planes = build_frustum_planes(0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.05, 512.0);
        let xs = [0, 1, -1, 5, -5, 30];
        let zs = [0, 1, -1, 5, -5, 0];
        for (&x, &z) in xs.iter().zip(zs.iter()) {
            let m = cull_chunks(&planes, &[x], &[z]);
            let sphere = chunk_visible_sphere_first(&planes, x, z);
            // sphere test is conservative: if sphere says invisible, planes must agree
            if !sphere {
                assert_eq!(m, 0);
            }
        }
    }
}

#[cfg(test)]
mod section_cull_tests {
    use super::*;
    use crate::frustum::build_frustum_planes;

    #[test]
    fn sections_behind_camera_culled_granular() {
        let planes = build_frustum_planes(0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.05, 512.0);
        // one chunk at +z (in front, visible), one at -z (behind camera)
        let masks = cull_sections(&planes, &[0, 0], &[1, -1], 4);
        assert_ne!(masks[0], 0, "chunk in front has visible sections");
        assert_eq!(masks[1], 0, "chunk behind camera fully culled");
    }
}

#[cfg(test)]
mod occlusion_par_tests {
    use super::*;

    #[test]
    fn par_matches_serial() {
        let w = 16usize;
        let d = 16usize;
        let mut hm = vec![64i32; w * d];
        hm[5 + 5 * w] = 200; // a hill that occludes
        let xs: Vec<i32> = (-2..=2).collect();
        let zs: Vec<i32> = (-2..=2).collect();
        assert_eq!(
            occlusion_cull(&hm, w, d, -32, -32, 8.0, 100.0, 8.0, &xs, &zs),
            occlusion_cull_par(&hm, w, d, -32, -32, 8.0, 100.0, 8.0, &xs, &zs)
        );
    }
}
