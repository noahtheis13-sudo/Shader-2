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

/// End-to-end pipeline tick benchmark (cull + entity + stats) over a
/// synthetic chunk grid; checksum prevents the optimizer from removing work.
pub fn bench_pipeline(iterations: u32, grid: i32, entities: usize) -> i64 {
    let mut p = crate::pipeline::Pipeline::new(crate::config::Config::default());
    let xs: Vec<i32> = (0..grid).collect();
    let zs: Vec<i32> = (0..grid).collect();
    let mut ents: Vec<crate::entity::TypedEntity> = Vec::with_capacity(entities);
    for i in 0..entities as u32 {
        ents.push(crate::entity::TypedEntity::new(
            crate::entity::Entity {
                id: i,
                min: (i as f64 % 64.0, 0.0, i as f64 % 64.0),
                max: (i as f64 % 64.0 + 1.0, 2.0, i as f64 % 64.0 + 1.0),
                vehicle: None,
            },
            crate::entity::EntityKind::Mob,
        ));
    }
    let mut acc = 0i64;
    for _ in 0..iterations.max(1) {
        let chunks: Vec<(i32, i32)> = xs
            .iter()
            .flat_map(|&x| zs.iter().map(move |&z| (x, z)))
            .collect();
        let stats = p.tick(
            0.0,
            1.0,
            0.0,
            0.0,
            0.0,
            90.0,
            16.0 / 9.0,
            &chunks,
            &[64i32; 64 * 64],
            64,
            64,
            -512,
            -512,
        );
        acc = acc.wrapping_add(stats.frustum_visible as i64);
        let vis = crate::entity::cull_entities_pro_par(
            &crate::frustum::build_frustum_planes(0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.05, 512.0),
            (0.0, 1.0, 0.0),
            (0.0, 0.0, 1.0),
            0.1,
            &ents,
            &[],
            0,
            0,
            0,
            (0, 0, 0),
        );
        acc = acc.wrapping_add(vis.iter().filter(|&&v| v).count() as i64);
    }
    acc
}

/// Benchmark AO computation over a full section face.
pub fn bench_ao(iterations: u32) -> i64 {
    let solid = |x: usize, y: usize, z: usize| y == 0 && x < 16 && z < 16;
    let mut acc = 0i64;
    for _ in 0..iterations.max(1) {
        for face in 0..6 {
            let ao = crate::ao::section_face_ao(face, &solid);
            acc = acc.wrapping_add(ao.iter().flatten().map(|&l| l as i64).sum::<i64>());
        }
    }
    acc
}

/// Full pipeline frame benchmark (cull + entities + rebuild drain).
pub fn bench_frame(iterations: u32, grid: i32, entities: usize) -> i64 {
    let mut p = crate::pipeline::Pipeline::new(crate::config::Config::default());
    let chunks: Vec<(i32, i32)> = (0..grid)
        .flat_map(|x| (0..grid).map(move |z| (x, z)))
        .collect();
    let hm = vec![64i32; 64 * 64];
    let ents: Vec<crate::entity::TypedEntity> = (0..entities as u32)
        .map(|i| {
            crate::entity::TypedEntity::new(
                crate::entity::Entity {
                    id: i,
                    min: (i as f64 % 64.0, 0.0, i as f64 % 64.0),
                    max: (i as f64 % 64.0 + 1.0, 2.0, i as f64 % 64.0 + 1.0),
                    vehicle: None,
                },
                crate::entity::EntityKind::Mob,
            )
        })
        .collect();
    let mut acc = 0i64;
    for _ in 0..iterations.max(1) {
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
        acc = acc.wrapping_add(stats.frustum_visible as i64);
        acc = acc.wrapping_add(ids.len() as i64);
        acc = acc.wrapping_add(rebuilt.len() as i64);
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
