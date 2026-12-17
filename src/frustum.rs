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
