//! Per-vertex ambient occlusion (Sodium-style) with smooth (bilinear)
//! interpolation — softens the hard blocky shadow edges and lets the mesh
//! pipeline bake AO into vertex colors instead of recomputing it per frame.

/// AO level 0 (fully occluded) ..= 3 (fully open).
pub type AoLevel = u8;

/// Classic Minecraft vertex AO: from the two side blocks and the corner
/// block around a face vertex. All opaque -> 0, all air -> 3.
pub fn vertex_ao(side1: bool, side2: bool, corner: bool) -> AoLevel {
    if side1 && side2 {
        0
    } else {
        3 - (side1 as u8 + side2 as u8 + corner as u8)
    }
}

/// Convert an AO level to a linear light factor (0.25 ..= 1.0).
pub fn ao_factor(ao: AoLevel) -> f32 {
    (ao.min(3) as f32 + 1.0) / 4.0
}

/// Combine AO with block light and sky light into a final vertex light
/// value in 0..=1 (both lights are 0..15, AO scales the result).
pub fn ao_light(ao: AoLevel, block_light: u8, sky_light: u8) -> f32 {
    let l = block_light.max(sky_light).min(15) as f32 / 15.0;
    (l * ao_factor(ao)).clamp(0.0, 1.0)
}

/// Bilinear smooth-AO interpolation across a quad's four corner AO levels.
/// u/v in 0..=1. Corners: (0,0)=ao00, (1,0)=ao10, (0,1)=ao01, (1,1)=ao11.
/// Parallel 3D grid smoother (rayon over cells) — same 2×2×2 box average as
/// [`crate::light::smooth_light`], identical output.
pub fn smooth_grid_par(light: &[f32], width: usize, height: usize, depth: usize) -> Vec<f32> {
    use rayon::prelude::*;
    let n = width * height * depth;
    assert_eq!(light.len(), n);
    (0..n)
        .into_par_iter()
        .map(|i| {
            let x = i % width;
            let z = (i / width) % depth;
            let y = i / (width * depth);
            let mut sum = 0.0f32;
            let mut count = 0u32;
            for dx in 0..=1usize {
                for dy in 0..=1usize {
                    for dz in 0..=1usize {
                        let nx = x + dx;
                        let ny = y + dy;
                        let nz = z + dz;
                        if nx < width && ny < height && nz < depth {
                            sum += light[nx + width * (nz + depth * ny)];
                            count += 1;
                        }
                    }
                }
            }
            sum / count as f32
        })
        .collect()
}

pub fn smooth_ao(
    ao00: AoLevel,
    ao10: AoLevel,
    ao01: AoLevel,
    ao11: AoLevel,
    u: f32,
    v: f32,
) -> f32 {
    let u = u.clamp(0.0, 1.0);
    let v = v.clamp(0.0, 1.0);
    let a = ao_factor(ao00) * (1.0 - u) + ao_factor(ao10) * u;
    let b = ao_factor(ao01) * (1.0 - u) + ao_factor(ao11) * u;
    a * (1.0 - v) + b * v
}

/// Compute AO for all 4 vertices of one face cell given the 3×3 neighborhood
/// of occlusion flags around that vertex in the face plane.
///
/// `occ` is a 3×3 array indexed [dy*3+dx], centered on the vertex:
/// ```text
///  0 1 2
///  3 4 5   (4 = the face cell itself, ignored)
///  6 7 8
/// ```
pub fn face_cell_ao(occ: &[bool; 9]) -> [AoLevel; 4] {
    [
        vertex_ao(occ[1], occ[3], occ[0]), // corner (-x,-y)
        vertex_ao(occ[1], occ[5], occ[2]), // corner (+x,-y)
        vertex_ao(occ[7], occ[3], occ[6]), // corner (-x,+y)
        vertex_ao(occ[7], occ[5], occ[8]), // corner (+x,+y)
    ]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fully_open_is_level_3() {
        assert_eq!(vertex_ao(false, false, false), 3);
        assert!((ao_factor(3) - 1.0).abs() < 1e-6);
    }

    #[test]
    fn both_sides_occluded_is_level_0() {
        assert_eq!(vertex_ao(true, true, true), 0);
        assert_eq!(vertex_ao(true, true, false), 0);
        assert!((ao_factor(0) - 0.25).abs() < 1e-6);
    }

    #[test]
    fn intermediate_levels() {
        assert_eq!(vertex_ao(true, false, false), 2);
        assert_eq!(vertex_ao(true, false, true), 1);
        assert_eq!(vertex_ao(false, false, true), 2);
    }

    #[test]
    fn ao_light_scales_by_ao() {
        let full = ao_light(3, 15, 15);
        let dark = ao_light(0, 15, 15);
        assert!((full - 1.0).abs() < 1e-6);
        assert!((dark - 0.25).abs() < 1e-6);
        // zero light stays zero
        assert_eq!(ao_light(3, 0, 0), 0.0);
    }

    #[test]
    fn smooth_ao_corners_match_factors() {
        let s = smooth_ao(0, 3, 3, 3, 0.0, 0.0);
        assert!((s - ao_factor(0)).abs() < 1e-6);
        let s = smooth_ao(0, 3, 3, 3, 1.0, 1.0);
        assert!((s - ao_factor(3)).abs() < 1e-6);
        // center of a 0..3 ramp is between
        let mid = smooth_ao(0, 3, 0, 3, 0.5, 0.5);
        assert!(mid > ao_factor(0) && mid < ao_factor(3));
    }

    #[test]
    fn face_cell_ao_all_air() {
        let occ = [false; 9];
        assert_eq!(face_cell_ao(&occ), [3, 3, 3, 3]);
    }

    #[test]
    fn face_cell_ao_fully_surrounded() {
        let occ = [true; 9];
        assert_eq!(face_cell_ao(&occ), [0, 0, 0, 0]);
    }
}

#[cfg(test)]
mod par_tests {
    use super::*;

    #[test]
    fn par_matches_serial() {
        let (w, h, d) = (6usize, 5usize, 4usize);
        let light: Vec<f32> = (0..w * h * d).map(|i| (i % 16) as f32).collect();
        assert_eq!(
            smooth_grid_par(&light, w, h, d),
            crate::light::smooth_light(
                &light.iter().map(|&v| v as u8).collect::<Vec<_>>(),
                w,
                h,
                d
            )
        );
    }
}
