use jni::objects::{JClass, JDoubleArray, JIntArray};
use jni::sys::{jint, jlong};
use jni::JNIEnv;

const ABI_VERSION: jint = 1;
const PLANE_COUNT: usize = 6;
const PLANE_FLOATS: usize = 4;
const CHUNK_SIZE: f64 = 16.0;
const WORLD_MIN_Y: f64 = -64.0;
const WORLD_MAX_Y: f64 = 320.0;
const MAX_CHUNKS: usize = 64;

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_nativebridge_NativeBridge_nativeVersion(
    _env: JNIEnv,
    _class: JClass,
) -> jint {
    ABI_VERSION
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_nativebridge_NativeBridge_cullChunks(
    env: JNIEnv,
    _class: JClass,
    planes: JDoubleArray,
    chunk_x: JIntArray,
    chunk_z: JIntArray,
) -> jlong {
    let plane_len = env.get_array_length(&planes).unwrap_or(0);
    if plane_len < (PLANE_COUNT * PLANE_FLOATS) as i32 {
        return 0;
    }
    let mut plane_buf = vec![0.0f64; plane_len as usize];
    if env
        .get_double_array_region(planes, 0, &mut plane_buf)
        .is_err()
    {
        return 0;
    }

    let x_len = env.get_array_length(&chunk_x).unwrap_or(0);
    let z_len = env.get_array_length(&chunk_z).unwrap_or(0);
    if x_len <= 0 || x_len != z_len || x_len as usize > MAX_CHUNKS {
        return 0;
    }
    let count = x_len as usize;
    let mut x_buf = vec![0i32; count];
    let mut z_buf = vec![0i32; count];
    if env.get_int_array_region(chunk_x, 0, &mut x_buf).is_err() {
        return 0;
    }
    if env.get_int_array_region(chunk_z, 0, &mut z_buf).is_err() {
        return 0;
    }

    let mut mask: jlong = 0;
    for i in 0..count {
        let min_x = x_buf[i] as f64 * CHUNK_SIZE;
        let max_x = min_x + CHUNK_SIZE;
        let min_z = z_buf[i] as f64 * CHUNK_SIZE;
        let max_z = min_z + CHUNK_SIZE;
        if aabb_visible(&plane_buf, min_x, max_x, min_z, max_z) {
            mask |= 1 << i;
        }
    }
    mask
}

fn aabb_visible(planes: &[f64], min_x: f64, max_x: f64, min_z: f64, max_z: f64) -> bool {
    for p in 0..PLANE_COUNT {
        let base = p * PLANE_FLOATS;
        let nx = planes[base];
        let ny = planes[base + 1];
        let nz = planes[base + 2];
        let d = planes[base + 3];

        let px = if nx >= 0.0 { max_x } else { min_x };
        let py = if ny >= 0.0 { WORLD_MAX_Y } else { WORLD_MIN_Y };
        let pz = if nz >= 0.0 { max_z } else { min_z };

        if nx * px + ny * py + nz * pz + d < 0.0 {
            return false;
        }
    }
    true
}

#[cfg(test)]
mod tests {
    use super::*;

    fn planes_90deg() -> Vec<f64> {
        let s = std::f64::consts::FRAC_1_SQRT_2;
        vec![
            0.0, 0.0, 1.0, -0.05,
            0.0, 0.0, -1.0, 512.0,
            s, 0.0, s, 0.0,
            -s, 0.0, s, 0.0,
            0.0, s, s, 0.0,
            0.0, -s, s, 0.0,
        ]
    }

    #[test]
    fn chunk_in_front_is_visible() {
        let p = planes_90deg();
        assert!(aabb_visible(&p, 0.0, 16.0, 0.0, 16.0));
    }

    #[test]
    fn chunk_behind_camera_is_culled() {
        let p = planes_90deg();
        assert!(!aabb_visible(&p, 0.0, 16.0, -160.0, -144.0));
    }

    #[test]
    fn chunk_beyond_far_plane_is_culled() {
        let p = planes_90deg();
        assert!(!aabb_visible(&p, 0.0, 16.0, 600.0, 616.0));
    }
}
