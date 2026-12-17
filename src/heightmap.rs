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
