use std::collections::VecDeque;

pub const SKY_LIGHT_MAX: u8 = 15;

pub fn flood_sky_light(blocks: &[i32], width: usize, height: usize, depth: usize) -> Vec<u8> {
    let n = width * height * depth;
    assert_eq!(blocks.len(), n);
    let mut light = vec![0u8; n];
    let mut queue: VecDeque<usize> = VecDeque::new();

    let idx = |x: usize, y: usize, z: usize| x + width * (z + depth * y);

    for x in 0..width {
        for z in 0..depth {
            let mut y = height - 1;
            while y > 0 && blocks[idx(x, y, z)] == 0 {
                let i = idx(x, y, z);
                if light[i] != SKY_LIGHT_MAX {
                    light[i] = SKY_LIGHT_MAX;
                    queue.push_back(i);
                }
                y -= 1;
            }
            if blocks[idx(x, 0, z)] == 0 {
                let i = idx(x, 0, z);
                if light[i] != SKY_LIGHT_MAX {
                    light[i] = SKY_LIGHT_MAX;
                    queue.push_back(i);
                }
            }
        }
    }

    while let Some(i) = queue.pop_front() {
        let level = light[i];
        if level <= 1 {
            continue;
        }
        let next = level - 1;
        let x = i % width;
        let z = (i / width) % depth;
        let y = i / (width * depth);
        // fixed stack array: no per-node allocation in the BFS hot loop
        let mut neighbors = [0usize; 6];
        let mut nn = 0usize;
        if x > 0 {
            neighbors[nn] = i - 1;
            nn += 1;
        }
        if x + 1 < width {
            neighbors[nn] = i + 1;
            nn += 1;
        }
        if z > 0 {
            neighbors[nn] = i - width;
            nn += 1;
        }
        if z + 1 < depth {
            neighbors[nn] = i + width;
            nn += 1;
        }
        if y > 0 {
            neighbors[nn] = i - width * depth;
            nn += 1;
        }
        if y + 1 < height {
            neighbors[nn] = i + width * depth;
            nn += 1;
        }
        for &j in &neighbors[..nn] {
            if blocks[j] == 0 && light[j] < next {
                light[j] = next;
                queue.push_back(j);
            }
        }
    }
    light
}

pub fn flood_block_light(
    blocks: &[i32],
    seeds: &[(usize, usize, usize)],
    width: usize,
    height: usize,
    depth: usize,
) -> Vec<u8> {
    let n = width * height * depth;
    assert_eq!(blocks.len(), n);
    let mut light = vec![0u8; n];
    let mut queue: VecDeque<usize> = VecDeque::new();
    let idx = |x: usize, y: usize, z: usize| x + width * (z + depth * y);
    for &(x, y, z) in seeds {
        if x < width && y < height && z < depth && blocks[idx(x, y, z)] == 0 {
            light[idx(x, y, z)] = SKY_LIGHT_MAX;
            queue.push_back(idx(x, y, z));
        }
    }
    while let Some(i) = queue.pop_front() {
        let level = light[i];
        if level <= 1 {
            continue;
        }
        let next = level - 1;
        let x = i % width;
        let z = (i / width) % depth;
        let y = i / (width * depth);
        // fixed stack array: no per-node allocation in the BFS hot loop
        let mut neighbors = [0usize; 6];
        let mut nn = 0usize;
        if x > 0 {
            neighbors[nn] = i - 1;
            nn += 1;
        }
        if x + 1 < width {
            neighbors[nn] = i + 1;
            nn += 1;
        }
        if z > 0 {
            neighbors[nn] = i - width;
            nn += 1;
        }
        if z + 1 < depth {
            neighbors[nn] = i + width;
            nn += 1;
        }
        if y > 0 {
            neighbors[nn] = i - width * depth;
            nn += 1;
        }
        if y + 1 < height {
            neighbors[nn] = i + width * depth;
            nn += 1;
        }
        for &j in &neighbors[..nn] {
            if blocks[j] == 0 && light[j] < next {
                light[j] = next;
                queue.push_back(j);
            }
        }
    }
    light
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn open_column_is_full_sky_light() {
        let (w, h, d) = (4usize, 8usize, 4usize);
        let blocks = vec![0i32; w * h * d];
        let light = flood_sky_light(&blocks, w, h, d);
        assert!(light.iter().all(|&l| l == SKY_LIGHT_MAX));
    }

    #[test]
    fn under_solid_block_light_drops() {
        let (w, h, d) = (5usize, 6usize, 5usize);
        let mut blocks = vec![0i32; w * h * d];
        let idx = |x: usize, y: usize, z: usize| x + w * (z + d * y);
        for x in 1..w - 1 {
            for z in 1..d - 1 {
                blocks[idx(x, h - 1, z)] = 1;
            }
        }
        let light = flood_sky_light(&blocks, w, h, d);
        let edge = light[idx(0, h - 2, 0)];
        let below = light[idx(2, h - 2, 2)];
        assert_eq!(edge, SKY_LIGHT_MAX);
        assert!(
            below < SKY_LIGHT_MAX,
            "expected reduced light below slab, got {}",
            below
        );
        assert!(below >= SKY_LIGHT_MAX - 2);
    }

    #[test]
    fn enclosed_cavity_is_dark() {
        let (w, h, d) = (5usize, 5usize, 5usize);
        let mut blocks = vec![0i32; w * h * d];
        let idx = |x: usize, y: usize, z: usize| x + w * (z + d * y);
        for x in 0..w {
            for y in 0..h {
                for z in 0..d {
                    if x == 0 || y == 0 || z == 0 || x == w - 1 || y == h - 1 || z == d - 1 {
                        blocks[idx(x, y, z)] = 1;
                    }
                }
            }
        }
        let light = flood_sky_light(&blocks, w, h, d);
        assert_eq!(light[idx(2, 2, 2)], 0);
    }

    #[test]
    fn block_light_spreads_from_torch() {
        let (w, h, d) = (7usize, 7usize, 7usize);
        let blocks = vec![0i32; w * h * d];
        let idx = |x: usize, y: usize, z: usize| x + w * (z + d * y);
        let light = flood_block_light(&blocks, &[(3, 3, 3)], w, h, d);
        assert_eq!(light[idx(3, 3, 3)], SKY_LIGHT_MAX);
        assert!(light[idx(3, 3, 0)] < SKY_LIGHT_MAX);
        assert!(light[idx(3, 3, 0)] > 0);
    }
}

/// FullBright: lift every light level to at least `level` (1..=15).
/// `level = 15` = classic fullbright, 0 disables the effect.
pub fn apply_fullbright(levels: &[u8], level: u8) -> Vec<u8> {
    let level = level.clamp(1, SKY_LIGHT_MAX);
    if level == 0 {
        return levels.to_vec();
    }
    levels.iter().map(|&l| l.max(level)).collect()
}

/// Full sky light everywhere (pure fullbright of a sky-light map).
pub fn fullbright_sky(width: usize, height: usize, depth: usize, level: u8) -> Vec<u8> {
    let n = width * height * depth;
    vec![level.clamp(1, SKY_LIGHT_MAX); n]
}

pub fn smooth_light(levels: &[u8], width: usize, height: usize, depth: usize) -> Vec<f32> {
    let n = width * height * depth;
    assert_eq!(levels.len(), n);
    use rayon::prelude::*;
    let out: Vec<f32> = (0..n)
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
                            sum += levels[nx + width * (nz + depth * ny)] as f32;
                            count += 1;
                        }
                    }
                }
            }
            sum / count as f32
        })
        .collect();
    out
}

/// Serial reference implementation (kept for tests and small volumes).
pub fn smooth_light_serial(levels: &[u8], width: usize, height: usize, depth: usize) -> Vec<f32> {
    let n = width * height * depth;
    assert_eq!(levels.len(), n);
    let idx = |x: usize, y: usize, z: usize| x + width * (z + depth * y);
    let mut out = vec![0.0f32; n];
    for x in 0..width {
        for y in 0..height {
            for z in 0..depth {
                let mut sum = 0.0f32;
                let mut count = 0u32;
                for dx in 0..=1usize {
                    for dy in 0..=1usize {
                        for dz in 0..=1usize {
                            let nx = x + dx;
                            let ny = y + dy;
                            let nz = z + dz;
                            if nx < width && ny < height && nz < depth {
                                sum += levels[idx(nx, ny, nz)] as f32;
                                count += 1;
                            }
                        }
                    }
                }
                out[idx(x, y, z)] = sum / count as f32;
            }
        }
    }
    out
}

#[cfg(test)]
mod smooth_tests {
    use super::*;

    #[test]
    fn fullbright_lifts_dark_areas() {
        let levels = vec![0u8, 3, 7, 15];
        let fb = apply_fullbright(&levels, 15);
        assert_eq!(fb, vec![15, 15, 15, 15]);
        // level never lowers existing light
        let fb10 = apply_fullbright(&levels, 10);
        assert_eq!(fb10, vec![10, 10, 10, 15]);
        // sky map is uniform
        assert!(fullbright_sky(2, 2, 2, 15).iter().all(|&v| v == 15));
    }

    #[test]
    fn parallel_matches_serial() {
        let (w, h, d) = (9usize, 7usize, 5usize);
        let mut levels = vec![0u8; w * h * d];
        for (i, v) in levels.iter_mut().enumerate() {
            *v = (i % 16) as u8;
        }
        assert_eq!(
            smooth_light(&levels, w, h, d),
            smooth_light_serial(&levels, w, h, d)
        );
    }

    #[test]
    fn flat_light_stays_flat() {
        let (w, h, d) = (4usize, 4usize, 4usize);
        let levels = vec![15u8; w * h * d];
        let out = smooth_light(&levels, w, h, d);
        assert!(out.iter().all(|&v| v == 15.0));
    }

    #[test]
    fn gradient_gets_smoothed() {
        let (w, h, d) = (4usize, 1usize, 1usize);
        let levels: Vec<u8> = (0..w).map(|x| (x * 5) as u8).collect();
        let out = smooth_light(&levels, w, h, d);
        assert!(
            out[1] > levels[1] as f32,
            "interior value should be pulled up by bright neighbor"
        );
        assert!(out[2] > levels[2] as f32, "pulled up toward bright end");
    }
}
