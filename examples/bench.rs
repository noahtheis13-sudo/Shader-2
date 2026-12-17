use rustperf::{bench, cull, frustum, heightmap, palette, rle};
use std::time::Instant;

fn time<F: FnMut() -> R, R>(label: &str, iters: u32, mut f: F) -> f64 {
    let start = Instant::now();
    for _ in 0..iters {
        std::hint::black_box(f());
    }
    let ms = start.elapsed().as_secs_f64() * 1000.0 / iters as f64;
    println!("{:>34}: {:8.3} ms/iter", label, ms);
    ms
}

fn main() {
    let size = 1_000_000usize;
    let data: Vec<i32> = (0..size)
        .map(|i| ((i as u32).wrapping_mul(2654435761) % 97) as i32)
        .collect();

    time("bench_core (1M i32 x 20)", 20, || {
        bench::bench_core(&data, 1)
    });

    let planes = frustum::build_frustum_planes(0.0, 100.0, 0.0, 0.7, 0.1, 1.0, 0.75, 0.05, 512.0);
    let xs: Vec<i32> = (0..64).collect();
    let zs: Vec<i32> = (0..64).collect();
    time("cull_chunks (64 chunks, serial)", 10_000, || {
        cull::cull_chunks(&planes, &xs, &zs)
    });
    time("cull_chunks_par (64 chunks, rayon)", 10_000, || {
        cull::cull_chunks_par(&planes, &xs, &zs)
    });

    time("pack_palette (1M x 4bit)", 50, || {
        palette::pack_palette(&data, 4)
    });
    let packed = palette::pack_palette(&data, 4);
    time("unpack_palette (1M x 4bit)", 50, || {
        palette::unpack_palette(&packed, 4, size)
    });
    println!(
        "  palette: {} ints -> {} u64 ({:.1}x smaller)",
        size,
        packed.len(),
        size as f64 * 4.0 / (packed.len() as f64 * 8.0)
    );

    let mut runs = Vec::new();
    for v in 0..1000i32 {
        for _ in 0..(1 + v % 64) {
            runs.push(v % 16);
        }
    }
    time(&format!("rle_encode ({} ints)", runs.len()), 50, || {
        rle::rle_encode(&runs)
    });
    let enc = rle::rle_encode(&runs);
    time("rle_decode", 50, || rle::rle_decode(&enc));
    println!(
        "  rle: {} ints -> {} ints ({:.1}x smaller)",
        runs.len(),
        enc.len(),
        runs.len() as f64 / enc.len() as f64
    );

    let (w, d, h) = (64usize, 64usize, 384usize);
    let mut blocks = vec![0i32; w * d * h];
    for x in 0..w {
        for z in 0..d {
            let top = (x * 7 + z * 13) % h;
            for y in 0..=top {
                blocks[x + z * w + y * w * d] = 1;
            }
        }
    }
    time("compute_heightmap (64x64x384, rayon)", 20, || {
        heightmap::compute_heightmap(&blocks, w, d, h, -64)
    });

    let hm: Vec<i32> = (0..48 * 48).map(|i| (i % 23) * 10).collect();
    time("occlusion_cull (25 chunks)", 10_000, || {
        cull::occlusion_cull(&hm, 48, 48, 0, 0, 8.0, 100.0, 8.0, &xs[..25], &zs[..25])
    });
}

// appended: greedy mesh + proto benches are exercised via tests; quick smoke here
#[allow(dead_code)]
fn extra() {
    let face = [true; 256];
    let q = rustperf::mesh::greedy_mesh(&face);
    println!("greedy_mesh full face: {} quad(s)", q.len());
}

#[allow(dead_code)]
fn extra2() {
    let states = vec![0i32; rustperf::codec::SECTION_VOLUME];
    let enc = rustperf::codec::encode_section(&states);
    println!(
        "codec: 4096 ints -> {} bytes ({:.1}x smaller)",
        enc.len(),
        4096.0 * 4.0 / enc.len() as f64
    );
}
