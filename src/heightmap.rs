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

/// Heightmap with dirty-rectangle tracking: after local block changes only
/// the affected columns are recomputed, not the whole map.
#[derive(Debug, Clone)]
pub struct HeightmapCache {
    pub width: usize,
    pub depth: usize,
    pub height: usize,
    pub min_y: i32,
    heights: Vec<i32>,
    dirty: Option<(usize, usize, usize, usize)>, // x0, z0, x1, z1 inclusive
    pub recomputed_columns: u64,
}

impl HeightmapCache {
    pub fn new(blocks: &[i32], width: usize, depth: usize, height: usize, min_y: i32) -> Self {
        let heights = compute_heightmap(blocks, width, depth, height, min_y);
        HeightmapCache {
            width,
            depth,
            height,
            min_y,
            heights,
            dirty: None,
            recomputed_columns: (width * depth) as u64,
        }
    }

    pub fn heights(&self) -> &[i32] {
        &self.heights
    }

    /// Mark a rectangle dirty (block changes inside it). Coalesces with the
    /// previous dirty rect so many small edits stay one rebuild.
    pub fn mark_dirty(&mut self, x0: usize, z0: usize, x1: usize, z1: usize) {
        let x0 = x0.min(self.width - 1);
        let z0 = z0.min(self.depth - 1);
        let x1 = x1.min(self.width - 1);
        let z1 = z1.min(self.depth - 1);
        self.dirty = Some(match self.dirty {
            None => (x0, z0, x1, z1),
            Some((a0, b0, a1, b1)) => (a0.min(x0), b0.min(z0), a1.max(x1), b1.max(z1)),
        });
    }

    pub fn dirty_rect(&self) -> Option<(usize, usize, usize, usize)> {
        self.dirty
    }

    /// Recompute only the dirty columns. Returns how many columns were
    /// recomputed (0 when nothing was dirty).
    pub fn refresh(&mut self, blocks: &[i32]) -> usize {
        let Some((x0, z0, x1, z1)) = self.dirty.take() else {
            return 0;
        };
        let cols = (x1 - x0 + 1) * (z1 - z0 + 1);
        update_heightmap_region(
            blocks,
            self.width,
            self.depth,
            self.height,
            self.min_y,
            &mut self.heights,
            x0,
            z0,
            x1,
            z1,
        );
        self.recomputed_columns += cols as u64;
        cols
    }
}

#[cfg(test)]
mod cache_tests {
    use super::*;

    fn world() -> (Vec<i32>, usize, usize, usize) {
        let (w, d, h) = (8usize, 8usize, 6usize);
        let plane = w * d;
        let mut blocks = vec![0i32; w * d * h];
        blocks[3 + 2 * w + 4 * plane] = 1;
        blocks[6 + 6 * w] = 1;
        (blocks, w, d, h)
    }

    #[test]
    fn dirty_tracking_recomputes_only_changed_region() {
        let (mut blocks, w, d, h) = world();
        let mut cache = HeightmapCache::new(&blocks, w, d, h, 0);
        assert_eq!(cache.refresh(&blocks), 0); // nothing dirty
        blocks[3 + 2 * w] = 1; // change at (3,2) ground level
        cache.mark_dirty(3, 2, 3, 2);
        cache.mark_dirty(4, 2, 4, 2); // coalesces into (3,2)-(4,2)
        assert_eq!(cache.dirty_rect(), Some((3, 2, 4, 2)));
        assert_eq!(cache.refresh(&blocks), 2);
        assert_eq!(cache.heights(), compute_heightmap(&blocks, w, d, h, 0));
        assert_eq!(cache.refresh(&blocks), 0);
    }
}
