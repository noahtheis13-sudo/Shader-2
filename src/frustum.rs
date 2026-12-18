use crate::cull::{PLANE_COUNT, PLANE_FLOATS};

#[allow(clippy::too_many_arguments)]
pub fn build_frustum_planes(
    cam_x: f64,
    cam_y: f64,
    cam_z: f64,
    yaw_rad: f64,
    pitch_rad: f64,
    tan_half_h_fov: f64,
    tan_half_v_fov: f64,
    near: f64,
    far: f64,
) -> [f64; PLANE_COUNT * PLANE_FLOATS] {
    let sin_yaw = yaw_rad.sin();
    let cos_yaw = yaw_rad.cos();
    let sin_pitch = pitch_rad.sin();
    let cos_pitch = pitch_rad.cos();

    let fwd = (-sin_yaw * cos_pitch, -sin_pitch, cos_yaw * cos_pitch);
    let right = (cos_yaw, 0.0, sin_yaw);
    let up = (-sin_yaw * sin_pitch, cos_pitch, cos_yaw * sin_pitch);

    let normals: [(f64, f64, f64); PLANE_COUNT] = [
        fwd,
        (-fwd.0, -fwd.1, -fwd.2),
        (
            right.0 + tan_half_h_fov * fwd.0,
            right.1 + tan_half_h_fov * fwd.1,
            right.2 + tan_half_h_fov * fwd.2,
        ),
        (
            -right.0 + tan_half_h_fov * fwd.0,
            -right.1 + tan_half_h_fov * fwd.1,
            -right.2 + tan_half_h_fov * fwd.2,
        ),
        (
            up.0 + tan_half_v_fov * fwd.0,
            up.1 + tan_half_v_fov * fwd.1,
            up.2 + tan_half_v_fov * fwd.2,
        ),
        (
            -up.0 + tan_half_v_fov * fwd.0,
            -up.1 + tan_half_v_fov * fwd.1,
            -up.2 + tan_half_v_fov * fwd.2,
        ),
    ];

    let mut planes = [0.0f64; PLANE_COUNT * PLANE_FLOATS];
    for (i, n) in normals.iter().enumerate() {
        let len = (n.0 * n.0 + n.1 * n.1 + n.2 * n.2).sqrt();
        let (nx, ny, nz) = (n.0 / len, n.1 / len, n.2 / len);
        let mut d = -(nx * cam_x + ny * cam_y + nz * cam_z);
        if i == 0 {
            d -= near;
        } else if i == 1 {
            d += far;
        }
        planes[i * PLANE_FLOATS] = nx;
        planes[i * PLANE_FLOATS + 1] = ny;
        planes[i * PLANE_FLOATS + 2] = nz;
        planes[i * PLANE_FLOATS + 3] = d;
    }
    planes
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::cull::aabb_visible_for_test;

    #[test]
    fn planes_face_correctly_at_90deg_fov() {
        let planes = build_frustum_planes(0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.05, 512.0);
        assert!(aabb_visible_for_test(&planes, 0.0, 16.0, 0.0, 16.0));
        assert!(!aabb_visible_for_test(&planes, 0.0, 16.0, -160.0, -144.0));
        assert!(!aabb_visible_for_test(&planes, 0.0, 16.0, 600.0, 616.0));
    }

    #[test]
    fn near_plane_offset_is_applied() {
        let planes = build_frustum_planes(0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 5.0, 512.0);
        assert!(!aabb_visible_for_test(&planes, 0.0, 16.0, 0.0, 2.0));
        assert!(aabb_visible_for_test(&planes, 0.0, 16.0, 0.0, 16.0));
    }
}

/// Extracts the 6 frustum planes from a column-major 4x4 view-projection matrix (Gribb/Hartmann).
pub fn planes_from_matrix(m: &[f32; 16]) -> [f64; PLANE_COUNT * PLANE_FLOATS] {
    let row = |r: usize, c: usize| m[c * 4 + r] as f64;
    let combos: [(usize, i32); 6] = [(0, 1), (0, -1), (1, 1), (1, -1), (2, 1), (2, -1)];
    let mut out = [0.0f64; PLANE_COUNT * PLANE_FLOATS];
    for (i, &(r, sign)) in combos.iter().enumerate() {
        let mut p = [
            row(3, 0) + sign as f64 * row(r, 0),
            row(3, 1) + sign as f64 * row(r, 1),
            row(3, 2) + sign as f64 * row(r, 2),
            row(3, 3) + sign as f64 * row(r, 3),
        ];
        let len = (p[0] * p[0] + p[1] * p[1] + p[2] * p[2]).sqrt();
        if len > 0.0 {
            for v in &mut p {
                *v /= len;
            }
        }
        out[i * 4..i * 4 + 4].copy_from_slice(&p);
    }
    out
}

#[cfg(test)]
mod matrix_tests {
    use super::*;
    use crate::cull::aabb_visible_for_test;

    fn perspective(fov_y: f64, aspect: f64, near: f64, far: f64) -> [f32; 16] {
        let f = 1.0 / (fov_y / 2.0).tan();
        let nf = 1.0 / (near - far);
        [
            (f / aspect) as f32,
            0.0,
            0.0,
            0.0,
            0.0,
            f as f32,
            0.0,
            0.0,
            0.0,
            0.0,
            ((far + near) * nf) as f32,
            -1.0,
            0.0,
            0.0,
            (2.0 * far * near * nf) as f32,
            0.0,
        ]
    }

    #[test]
    fn point_in_front_visible_behind_culled() {
        let m = perspective(90f64.to_radians(), 1.0, 0.1, 100.0);
        let planes = planes_from_matrix(&m);
        assert!(aabb_visible_for_test(&planes, -1.0, 1.0, -6.0, -4.0));
        assert!(!aabb_visible_for_test(&planes, -1.0, 1.0, 4.0, 6.0));
    }

    #[test]
    fn planes_are_normalized() {
        let m = perspective(60f64.to_radians(), 16.0 / 9.0, 0.1, 512.0);
        let planes = planes_from_matrix(&m);
        for p in 0..6 {
            let (a, b, c) = (planes[p * 4], planes[p * 4 + 1], planes[p * 4 + 2]);
            let len = (a * a + b * b + c * c).sqrt();
            assert!((len - 1.0).abs() < 1e-9);
        }
    }
}

/// 3D AABB vs. frustum planes (parsed array form). Returns false only when
/// the box is fully outside at least one plane.
pub fn aabb_visible_3d(planes: &[f64], min: (f64, f64, f64), max: (f64, f64, f64)) -> bool {
    for p in planes.as_chunks::<4>().0 {
        let (a, b, c, d) = (p[0], p[1], p[2], p[3]);
        let px = if a >= 0.0 { max.0 } else { min.0 };
        let py = if b >= 0.0 { max.1 } else { min.1 };
        let pz = if c >= 0.0 { max.2 } else { min.2 };
        if a * px + b * py + c * pz + d < 0.0 {
            return false;
        }
    }
    true
}

#[cfg(test)]
mod aabb3d_tests {
    use super::*;

    #[test]
    fn aabb3d_matches_entity_impl() {
        let planes = build_frustum_planes(0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.05, 512.0);
        // in front (+z at yaw 0) -> visible; behind -> not
        assert!(aabb_visible_3d(
            &planes,
            (-1.0, -1.0, 9.0),
            (1.0, 1.0, 11.0)
        ));
        assert!(!aabb_visible_3d(
            &planes,
            (-1.0, -1.0, -11.0),
            (1.0, 1.0, -9.0)
        ));
    }
}
