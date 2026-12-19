use rayon::prelude::*;

pub fn compute_heightmap(
    blocks: &[i32],
    width: usize,
    depth: usize,
    height: usize,
    min_y: i32,
) -> Vec<i32> {
    if width == 0 || depth == 0 || height == 0 || blocks.len() != width * depth * height {
        return Vec::new();
    }
    let plane = width * depth;
    (0..plane)
        .into_par_iter()
        .map(|i| {
            let x = i % width;
            let z = i / width;
            let col = &blocks[x + z * width..];
            let top = col
                .iter()
                .step_by(plane)
                .rposition(|&b| b != 0)
                .map(|y| y as i64)
                .unwrap_or(-1);
            (min_y as i64 + top) as i32
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn heightmap_finds_top_block() {
        let (w, d, h) = (2usize, 2usize, 4usize);
        let plane = w * d;
        let mut blocks = vec![0i32; w * d * h];
        blocks[2 * plane] = 1;
        blocks[1 + w] = 1;
        let heights = compute_heightmap(&blocks, w, d, h, -64);
        assert_eq!(heights, vec![-62, -65, -65, -64]);
    }

    #[test]
    fn heightmap_bad_input_returns_empty() {
        assert!(compute_heightmap(&[1, 2, 3], 2, 2, 2, 0).is_empty());
    }
}

/// Recompute only a sub-rectangle of the heightmap (e.g. after local block
/// changes) — much cheaper than the full map.
#[allow(clippy::too_many_arguments)]
pub fn update_heightmap_region(
    blocks: &[i32],
    width: usize,
    depth: usize,
    height: usize,
    min_y: i32,
    heightmap: &mut [i32],
    x0: usize,
    z0: usize,
    x1: usize,
    z1: usize,
) {
    assert_eq!(blocks.len(), width * depth * height);
    assert_eq!(heightmap.len(), width * depth);
    let plane = width * depth;
    for z in z0..=z1.min(depth - 1) {
        for x in x0..=x1.min(width - 1) {
            let col = &blocks[x + z * width..];
            let top = col
                .iter()
                .step_by(plane)
                .rposition(|&b| b != 0)
                .map(|y| y as i64)
                .unwrap_or(-1);
            heightmap[x + z * width] = (min_y as i64 + top) as i32;
        }
    }
}

#[cfg(test)]
mod region_tests {
    use super::*;

    #[test]
    fn region_update_matches_full() {
        let (w, d, h) = (8usize, 8usize, 6usize);
        let plane = w * d;
        let mut blocks = vec![0i32; w * d * h];
        blocks[3 + 2 * w + 4 * plane] = 1; // block high up at (3,2)
        blocks[6 + 6 * w] = 1; // at (6,6) ground level
        let full = compute_heightmap(&blocks, w, d, h, 0);
        let mut partial = vec![0i32; w * d];
        update_heightmap_region(&blocks, w, d, h, 0, &mut partial, 0, 0, w - 1, d - 1);
        assert_eq!(partial, full);
        // now change a block and update only its region
        blocks[3 + 2 * w + 4 * plane] = 0;
        update_heightmap_region(&blocks, w, d, h, 0, &mut partial, 2, 1, 4, 3);
        let full2 = compute_heightmap(&blocks, w, d, h, 0);
        assert_eq!(partial, full2);
    }
}
