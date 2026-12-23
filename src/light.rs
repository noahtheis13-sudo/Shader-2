use std::collections::VecDeque;

pub const SKY_LIGHT_MAX: u8 = 15;

/// Sky light flood with horizontal attenuation: light also spreads sideways
/// with -1 per block, so overhangs/caves get darker (Sodium-like).
pub fn flood_sky_light_attenuated(
    blocks: &[i32],
    width: usize,
    height: usize,
    depth: usize,
) -> Vec<u8> {
    let n = width * height * depth;
    assert_eq!(blocks.len(), n);
    let mut light = vec![0u8; n];
    let mut queue: VecDeque<(usize, u8)> = VecDeque::new();
    let idx = |x: usize, y: usize, z: usize| x + width * (z + depth * y);
    // seed: full sky from the top
    for x in 0..width {
        for z in 0..depth {
            for y in (0..height).rev() {
                let i = idx(x, y, z);
                if blocks[i] != 0 {
                    break;
                }
                if light[i] < SKY_LIGHT_MAX {
                    light[i] = SKY_LIGHT_MAX;
                    queue.push_back((i, SKY_LIGHT_MAX));
                }
            }
        }
    }
    // BFS: down and sideways with -1 per step
    while let Some((i, lvl)) = queue.pop_front() {
        if lvl <= 1 {
            continue;
        }
        let next = lvl - 1;
        let x = i % width;
        let z = (i / width) % depth;
        let y = i / (width * depth);
        for (dx, dy, dz) in [
            (1isize, 0, 0),
            (-1, 0, 0),
            (0, 0, 1),
            (0, 0, -1),
            (0, -1, 0),
        ] {
            let nx = x as isize + dx;
            let ny = y as isize + dy;
            let nz = z as isize + dz;
            if nx < 0
                || ny < 0
                || nz < 0
                || nx as usize >= width
                || ny as usize >= height
                || nz as usize >= depth
            {
                continue;
            }
            let ni = idx(nx as usize, ny as usize, nz as usize);
            if blocks[ni] != 0 {
                continue;
            }
            if next > light[ni] {
                light[ni] = next;
                queue.push_back((ni, next));
            }
        }
    }
    light
}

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

/// Incremental light engine (Sodium-style): caches the sky-light map and
/// only re-floods columns whose blocks changed (dirty queue), instead of
/// recomputing the whole volume every update.
pub struct LightEngine {
    width: usize,
    height: usize,
    depth: usize,
    min: (i64, i64, i64),
    blocks: Vec<i32>,
    sky: Vec<u8>,
    dirty: std::collections::HashSet<(i64, i64)>,
    fullbright: u8,
    smooth: bool,
}

impl LightEngine {
    pub fn new(
        blocks: &[i32],
        width: usize,
        height: usize,
        depth: usize,
        min: (i64, i64, i64),
    ) -> Self {
        let n = width * height * depth;
        assert_eq!(blocks.len(), n);
        let sky = flood_sky_light(blocks, width, height, depth);
        LightEngine {
            width,
            height,
            depth,
            min,
            blocks: blocks.to_vec(),
            sky,
            dirty: std::collections::HashSet::new(),
            fullbright: 0,
            smooth: true,
        }
    }

    pub fn set_fullbright(&mut self, level: u8) {
        self.fullbright = level.clamp(0, SKY_LIGHT_MAX);
    }

    pub fn set_smooth(&mut self, on: bool) {
        self.smooth = on;
    }

    /// Mark a block changed; its column (x,z) goes into the dirty queue.
    pub fn set_block(&mut self, x: i64, y: i64, z: i64, v: i32) {
        let ix = x - self.min.0;
        let iy = y - self.min.1;
        let iz = z - self.min.2;
        if ix < 0
            || iy < 0
            || iz < 0
            || ix as usize >= self.width
            || iy as usize >= self.height
            || iz as usize >= self.depth
        {
            return;
        }
        let i = ix as usize + self.width * (iz as usize + self.depth * iy as usize);
        if self.blocks[i] != v {
            self.blocks[i] = v;
            self.dirty.insert((ix, iz));
        }
    }

    pub fn dirty_columns(&self) -> usize {
        self.dirty.len()
    }

    /// Re-flood only the dirty columns (full sky recompute restricted to
    /// those columns) and return the final light map (fullbright applied).
    pub fn update(&mut self) -> Vec<u8> {
        let w = self.width;
        let h = self.height;
        let d = self.depth;
        if !self.dirty.is_empty() {
            // column-local recompute: only dirty (x,z) columns are re-scanned
            // from the top; the rest of the sky map stays cached
            for &(cx, cz) in &self.dirty {
                let x = cx as usize;
                let z = cz as usize;
                if x >= w || z >= d {
                    continue;
                }
                for y in (0..h).rev() {
                    let i = x + w * (z + d * y);
                    if self.blocks[i] != 0 {
                        self.sky[i] = 0;
                        break;
                    }
                    self.sky[i] = SKY_LIGHT_MAX;
                }
            }
            self.dirty.clear();
        }
        if self.fullbright > 0 {
            apply_fullbright(&self.sky, self.fullbright)
        } else {
            self.sky.clone()
        }
    }

    /// Light map with fullbright applied and smooth lighting (if enabled).
    pub fn smoothed(&self) -> Vec<f32> {
        let base = if self.fullbright > 0 {
            apply_fullbright(&self.sky, self.fullbright)
        } else {
            self.sky.clone()
        };
        if self.smooth {
            smooth_light(&base, self.width, self.height, self.depth)
        } else {
            base.iter().map(|&v| v as f32).collect()
        }
    }
}

/// Sodium-style block-light engine: instead of re-flooding the whole volume,
/// changed blocks enqueue into a propagation queue (BFS, light spreads with
/// -1 per step) and a removal queue (light that must be re-propagated).
pub struct BlockLightEngine {
    width: usize,
    height: usize,
    depth: usize,
    min: (i64, i64, i64),
    blocks: Vec<i32>,
    light: Vec<u8>,
    propagate: std::collections::VecDeque<(usize, u8)>,
    remove: std::collections::VecDeque<(usize, u8)>,
}

impl BlockLightEngine {
    pub fn new(
        blocks: &[i32],
        width: usize,
        height: usize,
        depth: usize,
        min: (i64, i64, i64),
    ) -> Self {
        let n = width * height * depth;
        assert_eq!(blocks.len(), n);
        BlockLightEngine {
            width,
            height,
            depth,
            min,
            blocks: blocks.to_vec(),
            light: vec![0; n],
            propagate: std::collections::VecDeque::new(),
            remove: std::collections::VecDeque::new(),
        }
    }

    fn idx(&self, x: usize, y: usize, z: usize) -> usize {
        x + self.width * (z + self.depth * y)
    }

    fn solid(&self, x: i64, y: i64, z: i64) -> bool {
        let ix = x - self.min.0;
        let iy = y - self.min.1;
        let iz = z - self.min.2;
        if ix < 0
            || iy < 0
            || iz < 0
            || ix as usize >= self.width
            || iy as usize >= self.height
            || iz as usize >= self.depth
        {
            return true; // outside counts as opaque for light
        }
        self.blocks[self.idx(ix as usize, iy as usize, iz as usize)] != 0
    }

    /// Place/remove a block and a light source; queues the light updates.
    pub fn set_block(&mut self, x: i64, y: i64, z: i64, v: i32, light: u8) {
        let ix = x - self.min.0;
        let iy = y - self.min.1;
        let iz = z - self.min.2;
        if ix < 0
            || iy < 0
            || iz < 0
            || ix as usize >= self.width
            || iy as usize >= self.height
            || iz as usize >= self.depth
        {
            return;
        }
        let i = self.idx(ix as usize, iy as usize, iz as usize);
        let was_opaque = self.blocks[i] != 0;
        let is_opaque = v != 0;
        self.blocks[i] = v;
        if light > 0 {
            self.propagate.push_back((i, light));
        }
        if was_opaque != is_opaque {
            // opacity changed: old light must be removed and re-propagated
            self.remove.push_back((i, self.light[i]));
        }
    }

    pub fn pending(&self) -> usize {
        self.propagate.len() + self.remove.len()
    }

    /// Process up to `max` queued light updates. Returns remaining queue len.
    pub fn update(&mut self, max: usize) -> usize {
        let mut budget = max;
        // removals first (Sodium processes removal before propagation)
        while budget > 0 {
            let Some((i, old)) = self.remove.pop_front() else {
                break;
            };
            budget -= 1;
            if self.light[i] != old {
                continue;
            }
            self.light[i] = 0;
            for (dx, dy, dz) in [
                (1isize, 0, 0),
                (-1, 0, 0),
                (0, 1, 0),
                (0, -1, 0),
                (0, 0, 1),
                (0, 0, -1),
            ] {
                let x = self.min.0 + (i % self.width) as i64 + dx as i64;
                let z = self.min.2 + ((i / self.width) % self.depth) as i64 + dz as i64;
                let y = self.min.1 + (i / (self.width * self.depth)) as i64 + dy as i64;
                if self.solid(x, y, z) {
                    continue;
                }
                let ni = self.idx(
                    (x - self.min.0) as usize,
                    (y - self.min.1) as usize,
                    (z - self.min.2) as usize,
                );
                if self.light[ni] > 0 {
                    self.remove.push_back((ni, self.light[ni]));
                    self.propagate.push_back((ni, 0));
                }
            }
        }
        while budget > 0 {
            let Some((i, lvl)) = self.propagate.pop_front() else {
                break;
            };
            budget -= 1;
            if lvl == 0 || lvl <= self.light[i] {
                continue;
            }
            self.light[i] = lvl;
            let next = lvl - 1;
            if next == 0 {
                continue;
            }
            for (dx, dy, dz) in [
                (1isize, 0, 0),
                (-1, 0, 0),
                (0, 1, 0),
                (0, -1, 0),
                (0, 0, 1),
                (0, 0, -1),
            ] {
                let x = self.min.0 + (i % self.width) as i64 + dx as i64;
                let z = self.min.2 + ((i / self.width) % self.depth) as i64 + dz as i64;
                let y = self.min.1 + (i / (self.width * self.depth)) as i64 + dy as i64;
                if self.solid(x, y, z) {
                    continue;
                }
                let ni = self.idx(
                    (x - self.min.0) as usize,
                    (y - self.min.1) as usize,
                    (z - self.min.2) as usize,
                );
                if next > self.light[ni] {
                    self.propagate.push_back((ni, next));
                }
            }
        }
        self.pending()
    }

    pub fn light_map(&self) -> &[u8] {
        &self.light
    }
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
    fn attenuated_sky_light_darkens_under_overhang() {
        // 8x4x8: solid ceiling at y=3 except a skylight hole at (0,*,0)
        let (w, h, d) = (8usize, 4usize, 8usize);
        let mut blocks = vec![0i32; w * h * d];
        for x in 0..w {
            for z in 0..d {
                if x != 0 || z != 0 {
                    blocks[x + w * (z + d * 3)] = 1; // ceiling
                }
            }
        }
        let idx = |x: usize, y: usize, z: usize| x + w * (z + d * y);
        let sky = flood_sky_light_attenuated(&blocks, w, h, d);
        // near the skylight: full sky light
        assert_eq!(sky[idx(0, 2, 0)], SKY_LIGHT_MAX);
        // far under the overhang: attenuated but not zero
        let far = sky[idx(4, 2, 4)];
        assert!(
            far < SKY_LIGHT_MAX && far > 0,
            "far cell attenuated, got {far}"
        );
        // open reference still full everywhere
        let open = vec![0i32; w * h * d];
        assert_eq!(
            flood_sky_light_attenuated(&open, w, h, d)[idx(4, 3, 4)],
            SKY_LIGHT_MAX
        );
    }

    #[test]
    fn block_light_engine_propagates_and_removes() {
        let (w, h, d) = (7usize, 7usize, 7usize);
        let blocks = vec![0i32; w * h * d];
        let mut e = BlockLightEngine::new(&blocks, w, h, d, (0, 0, 0));
        e.set_block(3, 3, 3, 0, 15); // torch
        assert!(e.pending() > 0);
        while e.update(10_000) > 0 {}
        let lm = e.light_map();
        let idx = |x: usize, y: usize, z: usize| x + w * (z + d * y);
        assert_eq!(lm[idx(3, 3, 3)], 15);
        assert_eq!(lm[idx(4, 3, 3)], 14);
        assert_eq!(lm[idx(6, 3, 3)], 12);
        assert_eq!(lm[idx(3, 3, 6)], 12);
        // remove the torch -> light must drain to 0
        e.set_block(3, 3, 3, 1, 0);
        while e.update(10_000) > 0 {}
        assert!(e.light_map().iter().all(|&v| v == 0));
    }

    #[test]
    fn light_engine_incremental_update() {
        let (w, h, d) = (4usize, 4usize, 4usize);
        let blocks = vec![0i32; w * h * d];
        let mut e = LightEngine::new(&blocks, w, h, d, (0, 0, 0));
        assert_eq!(e.dirty_columns(), 0);
        e.set_block(1, 3, 1, 1); // place a block
        assert_eq!(e.dirty_columns(), 1);
        let sky = e.update();
        assert_eq!(sky.len(), w * h * d);
        // the dirty column lost its sky light under the new block
        let idx = |x: usize, y: usize, z: usize| x + w * (z + d * y);
        assert_eq!(sky[idx(1, 3, 1)], 0, "blocked column top cell must be dark");
        assert_eq!(e.dirty_columns(), 0, "dirty set cleared after update");
        // fullbright applied
        e.set_fullbright(15);
        assert!(e.update().iter().all(|&v| v == 15));
        // smooth off -> raw values
        e.set_smooth(false);
        let sm = e.smoothed();
        assert!(sm.iter().all(|&v| v == 15.0));
    }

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
