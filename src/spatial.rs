use std::collections::HashMap;

#[derive(Default)]
pub struct SpatialHash {
    cell_size: f64,
    map: HashMap<(i64, i64, i64), Vec<u32>>,
}

impl SpatialHash {
    pub fn new(cell_size: f64) -> Self {
        SpatialHash {
            cell_size: cell_size.max(1.0),
            map: HashMap::new(),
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
        let c = self.cell(x, y, z);
        self.map.entry(c).or_default().push(id);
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
