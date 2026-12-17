use jni::objects::{JClass, JDoubleArray, JIntArray, JLongArray};
use jni::sys::{jdouble, jint, jintArray, jlong, jlongArray};
use jni::JNIEnv;
use rayon::prelude::*;

const ABI_VERSION: jint = 6;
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

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_nativebridge_NativeBridge_computeHeightmap(
    env: JNIEnv,
    _class: JClass,
    blocks: JIntArray,
    width: jint,
    depth: jint,
    height: jint,
    min_y: jint,
) -> jintArray {
    let w = width as usize;
    let d = depth as usize;
    let h = height as usize;
    let len = env.get_array_length(&blocks).unwrap_or(0) as usize;
    if w == 0 || d == 0 || h == 0 || len != w * d * h {
        return std::ptr::null_mut();
    }
    let mut buf = vec![0i32; len];
    if env.get_int_array_region(blocks, 0, &mut buf).is_err() {
        return std::ptr::null_mut();
    }

    let plane = w * d;
    let heights: Vec<jint> = (0..plane)
        .into_par_iter()
        .map(|i| {
            let x = i % w;
            let z = i / w;
            let mut top = -1i64;
            for y in (0..h).rev() {
                if buf[x + z * w + y * plane] != 0 {
                    top = y as i64;
                    break;
                }
            }
            (min_y as i64 + top) as jint
        })
        .collect();

    let arr = match env.new_int_array(heights.len() as i32) {
        Ok(a) => a,
        Err(_) => return std::ptr::null_mut(),
    };
    if env.set_int_array_region(&arr, 0, &heights).is_err() {
        return std::ptr::null_mut();
    }
    arr.as_raw()
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_nativebridge_NativeBridge_packPalette(
    env: JNIEnv,
    _class: JClass,
    states: JIntArray,
    bits: jint,
) -> jlongArray {
    let len = env.get_array_length(&states).unwrap_or(0) as usize;
    let bits = (bits as usize).clamp(1, 32);
    let mut buf = vec![0i32; len];
    if len > 0 && env.get_int_array_region(states, 0, &mut buf).is_err() {
        return std::ptr::null_mut();
    }
    let packed = pack_bits(&buf, bits);
    let arr = match env.new_long_array(packed.len() as i32) {
        Ok(a) => a,
        Err(_) => return std::ptr::null_mut(),
    };
    let as_jlong: Vec<jlong> = packed.iter().map(|&v| v as jlong).collect();
    if env.set_long_array_region(&arr, 0, &as_jlong).is_err() {
        return std::ptr::null_mut();
    }
    arr.as_raw()
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_nativebridge_NativeBridge_unpackPalette(
    env: JNIEnv,
    _class: JClass,
    packed: JLongArray,
    bits: jint,
    count: jint,
) -> jintArray {
    let bits = (bits as usize).clamp(1, 32);
    let count = count.max(0) as usize;
    let len = env.get_array_length(&packed).unwrap_or(0) as usize;
    let mut buf = vec![0i64; len];
    if len > 0 && env.get_long_array_region(packed, 0, &mut buf).is_err() {
        return std::ptr::null_mut();
    }
    let states = unpack_bits(&buf, bits, count);
    let arr = match env.new_int_array(states.len() as i32) {
        Ok(a) => a,
        Err(_) => return std::ptr::null_mut(),
    };
    if env.set_int_array_region(&arr, 0, &states).is_err() {
        return std::ptr::null_mut();
    }
    arr.as_raw()
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_nativebridge_NativeBridge_occlusionCull(
    env: JNIEnv,
    _class: JClass,
    heightmap: JIntArray,
    width: jint,
    depth: jint,
    min_x: jint,
    min_z: jint,
    cam_x: jdouble,
    cam_y: jdouble,
    cam_z: jdouble,
    chunk_x: JIntArray,
    chunk_z: JIntArray,
) -> jlong {
    let w = width as usize;
    let d = depth as usize;
    let hm_len = env.get_array_length(&heightmap).unwrap_or(0) as usize;
    if w == 0 || d == 0 || hm_len != w * d {
        return 0;
    }
    let mut hm = vec![0i32; hm_len];
    if env.get_int_array_region(heightmap, 0, &mut hm).is_err() {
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
    if env.get_int_array_region(chunk_x, 0, &mut x_buf).is_err()
        || env.get_int_array_region(chunk_z, 0, &mut z_buf).is_err()
    {
        return 0;
    }

    let mut mask: jlong = 0;
    for i in 0..count {
        if chunk_visible_by_horizon(
            &hm, w, d, min_x as i64, min_z as i64,
            cam_x, cam_y, cam_z,
            x_buf[i] as f64, z_buf[i] as f64,
        ) {
            mask |= 1 << i;
        }
    }
    mask
}

fn chunk_visible_by_horizon(
    hm: &[i32], w: usize, d: usize, min_x: i64, min_z: i64,
    cam_x: f64, cam_y: f64, cam_z: f64,
    chunk_cx: f64, chunk_cz: f64,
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
        if dist * t > dist - 8.0 {
            break;
        }
        let px = cam_x + dx * t;
        let pz = cam_z + dz * t;
        let ix = px.floor() as i64 - min_x;
        let iz = pz.floor() as i64 - min_z;
        if ix >= 0 && iz >= 0 && (ix as usize) < w && (iz as usize) < d {
            let h = hm[ix as usize + iz as usize * w] as f64;
            let d_here = dist * t;
            if d_here > 0.5 {
                let angle = (h - cam_y) / d_here;
                if angle > max_occluder {
                    max_occluder = angle;
                }
            }
        }
    }

    chunk_angle >= max_occluder
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_nativebridge_NativeBridge_nativeBench(
    env: JNIEnv,
    _class: JClass,
    data: JIntArray,
    iterations: jint,
) -> jlong {
    let len = env.get_array_length(&data).unwrap_or(0) as usize;
    let mut buf = vec![0i32; len];
    if len > 0 && env.get_int_array_region(data, 0, &mut buf).is_err() {
        return 0;
    }
    bench_core(&buf, iterations.max(0)) as jlong
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_nativebridge_NativeBridge_diffMasks(
    _env: JNIEnv,
    _class: JClass,
    prev: jlong,
    curr: jlong,
) -> jlong {
    diff_masks(prev, curr)
}

fn diff_masks(prev: jlong, curr: jlong) -> jlong {
    (prev ^ curr) as jlong
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_nativebridge_NativeBridge_rleCompress(
    env: JNIEnv,
    _class: JClass,
    data: JIntArray,
) -> jintArray {
    let len = env.get_array_length(&data).unwrap_or(0) as usize;
    let mut buf = vec![0i32; len];
    if len > 0 && env.get_int_array_region(data, 0, &mut buf).is_err() {
        return std::ptr::null_mut();
    }
    let encoded = rle_encode(&buf);
    let arr = match env.new_int_array(encoded.len() as i32) {
        Ok(a) => a,
        Err(_) => return std::ptr::null_mut(),
    };
    if env.set_int_array_region(&arr, 0, &encoded).is_err() {
        return std::ptr::null_mut();
    }
    arr.as_raw()
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_nativebridge_NativeBridge_rleDecompress(
    env: JNIEnv,
    _class: JClass,
    encoded: JIntArray,
) -> jintArray {
    let len = env.get_array_length(&encoded).unwrap_or(0) as usize;
    let mut buf = vec![0i32; len];
    if len > 0 && env.get_int_array_region(encoded, 0, &mut buf).is_err() {
        return std::ptr::null_mut();
    }
    let decoded = rle_decode(&buf);
    let arr = match env.new_int_array(decoded.len() as i32) {
        Ok(a) => a,
        Err(_) => return std::ptr::null_mut(),
    };
    if env.set_int_array_region(&arr, 0, &decoded).is_err() {
        return std::ptr::null_mut();
    }
    arr.as_raw()
}

fn rle_encode(data: &[i32]) -> Vec<i32> {
    let mut out = Vec::with_capacity(data.len() / 2 + 2);
    let mut i = 0;
    while i < data.len() {
        let v = data[i];
        let mut run = 1usize;
        while i + run < data.len() && data[i + run] == v && run < i32::MAX as usize {
            run += 1;
        }
        out.push(run as i32);
        out.push(v);
        i += run;
    }
    out
}

fn rle_decode(encoded: &[i32]) -> Vec<i32> {
    let mut out = Vec::new();
    let mut i = 0;
    while i + 1 < encoded.len() {
        let run = encoded[i].max(0) as usize;
        let v = encoded[i + 1];
        for _ in 0..run {
            out.push(v);
        }
        i += 2;
    }
    out
}

fn bench_core(data: &[i32], iterations: i32) -> i64 {
    let mut acc: i64 = 0;
    for _ in 0..iterations {
        for &v in data {
            acc = acc.wrapping_add(v as i64);
        }
    }
    acc
}

fn pack_bits(values: &[i32], bits: usize) -> Vec<u64> {
    let per_long = 64 / bits;
    let longs = values.len().div_ceil(per_long);
    let mask: u64 = if bits >= 32 { u64::from(u32::MAX) } else { (1u64 << bits) - 1 };
    let mut out = vec![0u64; longs];
    for (i, &v) in values.iter().enumerate() {
        let slot = (i % per_long) * bits;
        out[i / per_long] |= ((v as u32 as u64) & mask) << slot;
    }
    out
}

fn unpack_bits(packed: &[i64], bits: usize, count: usize) -> Vec<jint> {
    let per_long = 64 / bits;
    let mask: u64 = if bits >= 32 { u64::from(u32::MAX) } else { (1u64 << bits) - 1 };
    let mut out = Vec::with_capacity(count);
    for i in 0..count {
        let slot = (i % per_long) * bits;
        let v = ((packed[i / per_long] as u64) >> slot) & mask;
        out.push(v as u32 as jint);
    }
    out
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

    #[test]
    fn palette_roundtrip() {
        let values: Vec<i32> = (0..1000).map(|i| (i * 7 + 3) % 16).collect();
        for bits in [1usize, 4, 5, 8, 16, 32] {
            let max_val = if bits >= 32 { i32::MAX } else { (1i32 << bits) - 1 };
            let clipped: Vec<i32> = values.iter().map(|v| (*v).min(max_val)).collect();
            let packed = pack_bits(&clipped, bits);
            let back = unpack_bits(&packed.iter().map(|&v| v as i64).collect::<Vec<_>>(), bits, clipped.len());
            assert_eq!(back, clipped, "roundtrip failed for bits={}", bits);
        }
    }

    #[test]
    fn palette_packed_size_is_smaller_than_int_array() {
        let values = vec![5i32; 4096];
        let packed = pack_bits(&values, 4);
        assert!(packed.len() * 8 < values.len() * 4);
    }

    #[test]
    fn occlusion_flat_world_all_visible() {
        let w = 32usize;
        let d = 32usize;
        let hm = vec![0i32; w * d];
        for cx in [0.0f64, 16.0, 32.0] {
            for cz in [0.0f64, 16.0] {
                assert!(chunk_visible_by_horizon(&hm, w, d, 0, 0, 8.0, 100.0, 8.0, cx + 8.0, cz + 8.0));
            }
        }
    }

    #[test]
    fn occlusion_wall_hides_far_chunk() {
        let w = 64usize;
        let d = 64usize;
        let mut hm = vec![0i32; w * d];
        for x in 32..36 {
            for z in 0..d {
                hm[x + z * w] = 200;
            }
        }
        let cam = (-24.0f64, 100.0, 8.0);
        assert!(chunk_visible_by_horizon(&hm, w, d, -32, -32, cam.0, cam.1, cam.2, -8.0, 8.0));
        assert!(!chunk_visible_by_horizon(&hm, w, d, -32, -32, cam.0, cam.1, cam.2, 8.0, 8.0));
    }

    #[test]
    fn rle_roundtrip() {
        let mut data = Vec::new();
        let mut v = 0i32;
        for _ in 0..50 {
            let run = 1 + (v % 7) as usize;
            for _ in 0..run {
                data.push(v);
            }
            v += 1;
        }
        let enc = rle_encode(&data);
        assert!(enc.len() < data.len());
        assert_eq!(rle_decode(&enc), data);
    }

    #[test]
    fn rle_worst_case_is_constant_data() {
        let data = vec![42i32; 10_000];
        let enc = rle_encode(&data);
        assert_eq!(enc.len(), 2);
        assert_eq!(rle_decode(&enc), data);
    }

    #[test]
    fn diff_masks_finds_changed_bits() {
        assert_eq!(diff_masks(0b1010, 0b1010), 0);
        assert_eq!(diff_masks(0b1010, 0b0110), 0b1100);
        assert_eq!(diff_masks(-1, 0), -1);
    }

    #[test]
    fn bench_core_checksum_is_deterministic() {
        let data: Vec<i32> = (0..1000).map(|i| (i * 31) % 97).collect();
        assert_eq!(bench_core(&data, 10), bench_core(&data, 10));
        assert_ne!(bench_core(&data, 10), bench_core(&data, 11));
    }

    #[test]
    fn heightmap_finds_top_block() {
        let w = 2usize;
        let d = 2usize;
        let h = 4usize;
        let plane = w * d;
        let mut blocks = vec![0i32; w * d * h];
        blocks[0 + 0 * w + 2 * plane] = 1;
        blocks[1 + 1 * w + 0 * plane] = 1;
        let min_y = -64i32;
        let heights: Vec<jint> = (0..plane)
            .into_par_iter()
            .map(|i| {
                let x = i % w;
                let z = i / w;
                let mut top = -1i64;
                for y in (0..h).rev() {
                    if blocks[x + z * w + y * plane] != 0 {
                        top = y as i64;
                        break;
                    }
                }
                (min_y as i64 + top) as jint
            })
            .collect();
        assert_eq!(heights, vec![-62, -65, -65, -64]);
    }
}
