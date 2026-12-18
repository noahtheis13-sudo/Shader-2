pub fn bench_core(data: &[i32], iterations: i32) -> i64 {
    let mut acc: i64 = 0;
    for _ in 0..iterations.max(0) {
        for &v in data {
            acc = acc.wrapping_add(v as i64);
        }
    }
    acc
}

/// Benchmark the cull pipeline over a synthetic chunk grid; returns
/// checksum so the work cannot be optimized away.
pub fn bench_cull(iterations: u32, grid: i32) -> i64 {
    use crate::frustum::build_frustum_planes;
    let planes = build_frustum_planes(0.0, 100.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.05, 512.0);
    let xs: Vec<i32> = (0..grid).collect();
    let zs: Vec<i32> = (0..grid).collect();
    let mut acc = 0i64;
    for _ in 0..iterations.max(1) {
        acc = acc.wrapping_add(crate::cull::cull_chunks(&planes, &xs, &zs));
        acc = acc.wrapping_add(crate::cull::cull_chunks_wide(&planes, &xs, &zs).count() as i64);
    }
    acc
}

/// Benchmark meshing a full solid section.
pub fn bench_mesh(iterations: u32) -> i64 {
    let blocks = [1i32; 4096];
    let mut acc = 0i64;
    for _ in 0..iterations.max(1) {
        acc = acc.wrapping_add(crate::mesh::section_quad_count(&blocks) as i64);
    }
    acc
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bench_core_checksum_is_deterministic() {
        let data: Vec<i32> = (0..1000).map(|i| (i * 31) % 97).collect();
        assert_eq!(bench_core(&data, 10), bench_core(&data, 10));
        assert_ne!(bench_core(&data, 10), bench_core(&data, 11));
    }
}
