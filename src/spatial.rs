use std::collections::HashMap;

#[derive(Default)]
pub struct SpatialHash {
    cell_size: f64,
    map: HashMap<(i64, i64, i64), Vec<u32>>,
    positions: HashMap<u32, (f64, f64, f64)>,
}

impl SpatialHash {
    pub fn new(cell_size: f64) -> Self {
        SpatialHash {
            cell_size: cell_size.max(1.0),
            map: HashMap::new(),
            positions: HashMap::new(),
        }
    }

    fn cell(&self, x: f64, y: f64, z: f64) -> (i64, i64, i64) {
        (
            (x / self.cell_size).floor() as i64,
            (y / self.cell_size).floor() as i64,
            (z / self.cell_size).floor() as i64,
        )
    }

    pub fn insert(&mut self, id: u32, x: f64, y: f64, z: f64) {
        self.remove(id);
        let c = self.cell(x, y, z);
        self.map.entry(c).or_default().push(id);
        self.positions.insert(id, (x, y, z));
    }

    /// Remove an entity by id (uses the stored position).
    pub fn remove(&mut self, id: u32) -> bool {
        if let Some((x, y, z)) = self.positions.remove(&id) {
            let c = self.cell(x, y, z);
            if let Some(v) = self.map.get_mut(&c) {
                v.retain(|&i| i != id);
                if v.is_empty() {
                    self.map.remove(&c);
                }
            }
            return true;
        }
        false
    }

    /// Move an entity to a new position.
    pub fn update(&mut self, id: u32, x: f64, y: f64, z: f64) {
        self.insert(id, x, y, z);
    }

    pub fn position(&self, id: u32) -> Option<(f64, f64, f64)> {
        self.positions.get(&id).copied()
    }

    pub fn len(&self) -> usize {
        self.positions.len()
    }

    pub fn is_empty(&self) -> bool {
        self.positions.is_empty()
    }

    /// All ids within `radius` of `center` (uses the cell neighborhood, so it
    /// also finds entities whose cell border is crossed).
    pub fn query_radius(&self, center: (f64, f64, f64), radius: f64) -> Vec<u32> {
        let r = radius.max(0.0);
        let c0 = self.cell(
            center.0 - r - self.cell_size,
            center.1 - r - self.cell_size,
            center.2 - r - self.cell_size,
        );
        let c1 = self.cell(
            center.0 + r + self.cell_size,
            center.1 + r + self.cell_size,
            center.2 + r + self.cell_size,
        );
        let mut out = Vec::new();
        for cx in c0.0..=c1.0 {
            for cy in c0.1..=c1.1 {
                for cz in c0.2..=c1.2 {
                    if let Some(ids) = self.map.get(&(cx, cy, cz)) {
                        out.extend_from_slice(ids);
                    }
                }
            }
        }
        let r2 = r * r;
        out.retain(|&id| {
            if let Some(&(x, y, z)) = self.positions.get(&id) {
                let dx = x - center.0;
                let dy = y - center.1;
                let dz = z - center.2;
                dx * dx + dy * dy + dz * dz <= r2
            } else {
                false
            }
        });
        out.sort_unstable();
        out.dedup();
        out
    }

    /// Parallel variant of [`query_radius`] (rayon over candidate cells).
    pub fn query_radius_par(&self, center: (f64, f64, f64), radius: f64) -> Vec<u32> {
        use rayon::prelude::*;
        let r2 = radius * radius;
        let (cx, cy, cz) = center;
        let cs = self.cell_size;
        let min_cell = (
            ((cx - radius) / cs).floor() as i64,
            ((cy - radius) / cs).floor() as i64,
            ((cz - radius) / cs).floor() as i64,
        );
        let max_cell = (
            ((cx + radius) / cs).floor() as i64,
            ((cy + radius) / cs).floor() as i64,
            ((cz + radius) / cs).floor() as i64,
        );
        let mut cells: Vec<(i64, i64, i64)> = Vec::new();
        for gx in min_cell.0..=max_cell.0 {
            for gy in min_cell.1..=max_cell.1 {
                for gz in min_cell.2..=max_cell.2 {
                    cells.push((gx, gy, gz));
                }
            }
        }
        let mut out: Vec<u32> = cells
            .par_iter()
            .flat_map(|cell| {
                let ids = self.map.get(cell).cloned().unwrap_or_default();
                ids.into_par_iter()
                    .filter_map(|id| {
                        let (x, y, z) = self.positions.get(&id)?;
                        let dx = x - cx;
                        let dy = y - cy;
                        let dz = z - cz;
                        if dx * dx + dy * dy + dz * dz <= r2 {
                            Some(id)
                        } else {
                            None
                        }
                    })
                    .collect::<Vec<u32>>()
            })
            .collect();
        out.sort_unstable();
        out
    }

    /// Parallel variant of [`query_aabb`] (rayon over candidate cells) —
    /// same semantics: all ids whose cell overlaps the box.
    pub fn query_aabb_par(&self, min: (f64, f64, f64), max: (f64, f64, f64)) -> Vec<u32> {
        use rayon::prelude::*;
        let c0 = self.cell(min.0, min.1, min.2);
        let c1 = self.cell(max.0, max.1, max.2);
        let mut out: Vec<u32> = (c0.0..=c1.0)
            .into_par_iter()
            .flat_map(|cx| {
                (c0.1..=c1.1)
                    .into_par_iter()
                    .flat_map(move |cy| {
                        (c0.2..=c1.2)
                            .into_par_iter()
                            .flat_map(move |cz| {
                                self.map.get(&(cx, cy, cz)).cloned().unwrap_or_default()
                            })
                            .collect::<Vec<u32>>()
                    })
                    .collect::<Vec<u32>>()
            })
            .collect();
        out.sort_unstable();
        out.dedup();
        out
    }

    /// Id of the nearest entity to `point` (by squared distance), if any.
    pub fn nearest(&self, point: (f64, f64, f64)) -> Option<u32> {
        let mut best: Option<(u32, f64)> = None;
        for (&id, &(x, y, z)) in &self.positions {
            let dx = x - point.0;
            let dy = y - point.1;
            let dz = z - point.2;
            let d2 = dx * dx + dy * dy + dz * dz;
            if best.map(|(_, bd)| d2 < bd).unwrap_or(true) {
                best = Some((id, d2));
            }
        }
        best.map(|(id, _)| id)
    }

    pub fn query_aabb(&self, min: (f64, f64, f64), max: (f64, f64, f64)) -> Vec<u32> {
        let c0 = self.cell(min.0, min.1, min.2);
        let c1 = self.cell(max.0, max.1, max.2);
        let mut out = Vec::new();
        for cx in c0.0..=c1.0 {
            for cy in c0.1..=c1.1 {
                for cz in c0.2..=c1.2 {
                    if let Some(ids) = self.map.get(&(cx, cy, cz)) {
                        out.extend_from_slice(ids);
                    }
                }
            }
        }
        out.sort_unstable();
        out.dedup();
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn query_radius_finds_nearby_only() {
        let mut h = SpatialHash::new(16.0);
        h.insert(1, 0.0, 0.0, 0.0);
        h.insert(2, 5.0, 0.0, 0.0);
        h.insert(3, 30.0, 0.0, 0.0);
        let hits = h.query_radius((0.0, 0.0, 0.0), 10.0);
        assert_eq!(hits, vec![1, 2]);
    }

    #[test]
    fn remove_and_update_work() {
        let mut h = SpatialHash::new(16.0);
        h.insert(1, 0.0, 0.0, 0.0);
        h.insert(2, 1.0, 0.0, 0.0);
        assert!(h.remove(1));
        assert_eq!(h.len(), 1);
        h.update(2, 100.0, 0.0, 0.0);
        assert_eq!(h.position(2), Some((100.0, 0.0, 0.0)));
        let hits = h.query_aabb((0.0, -1.0, -1.0), (5.0, 1.0, 1.0));
        assert!(
            hits.is_empty(),
            "moved entity must not be found at old spot"
        );
    }

    #[test]
    fn query_returns_only_inside_entities() {
        let mut h = SpatialHash::new(16.0);
        h.insert(1, 0.0, 0.0, 0.0);
        h.insert(2, 5.0, 5.0, 5.0);
        h.insert(3, 100.0, 0.0, 0.0);
        let hits = h.query_aabb((0.0, 0.0, 0.0), (10.0, 10.0, 10.0));
        assert_eq!(hits, vec![1, 2]);
    }

    #[test]
    fn query_spans_multiple_cells() {
        let mut h = SpatialHash::new(4.0);
        h.insert(7, -1.0, 0.0, 0.0);
        h.insert(8, 9.0, 0.0, 0.0);
        let hits = h.query_aabb((-2.0, -2.0, -2.0), (10.0, 2.0, 2.0));
        assert_eq!(hits, vec![7, 8]);
    }
}

#[cfg(test)]
mod par_tests {
    use super::*;

    #[test]
    fn nearest_finds_closest() {
        let mut s = SpatialHash::new(4.0);
        s.insert(1, 0.0, 0.0, 0.0);
        s.insert(2, 10.0, 0.0, 0.0);
        s.insert(3, 3.0, 0.0, 0.0);
        assert_eq!(s.nearest((2.0, 0.0, 0.0)), Some(3));
        assert_eq!(SpatialHash::new(4.0).nearest((0.0, 0.0, 0.0)), None);
    }

    #[test]
    fn aabb_par_matches_serial() {
        let mut s = SpatialHash::new(4.0);
        for i in 0..400u32 {
            s.insert(i, i as f64 * 0.9, i as f64 * 0.2, i as f64 * 0.5);
        }
        let mut a = s.query_aabb((-5.0, -5.0, -5.0), (50.0, 50.0, 50.0));
        let b = s.query_aabb_par((-5.0, -5.0, -5.0), (50.0, 50.0, 50.0));
        a.sort_unstable();
        assert_eq!(a, b);
    }

    #[test]
    fn par_matches_serial() {
        let mut s = SpatialHash::new(4.0);
        for i in 0..500u32 {
            s.insert(i, i as f64 * 0.7, i as f64 * 0.3, i as f64 * 1.1);
        }
        let a = s.query_radius((10.0, 10.0, 10.0), 20.0);
        let b = s.query_radius_par((10.0, 10.0, 10.0), 20.0);
        let mut a = a;
        a.sort_unstable();
        assert_eq!(a, b);
    }
}
