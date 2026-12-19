//! Render regions (Sodium-style): the world is split into regions of
//! `REGION_SECTIONS`³ sections; each section has a dirty flag so only changed
//! sections are rebuilt, and a region knows its dirty set at a glance.

pub const REGION_SECTIONS: usize = 4; // 4x4x4 sections = 64x64x64 blocks
pub const SECTIONS_PER_REGION: usize = REGION_SECTIONS * REGION_SECTIONS * REGION_SECTIONS;

#[derive(Debug, Clone)]
pub struct RenderRegion {
    pub origin: (i32, i32, i32), // section coords
    dirty: [bool; SECTIONS_PER_REGION],
    rebuilds: u64,
    cleanups: u64,
}

impl RenderRegion {
    pub fn new(origin: (i32, i32, i32)) -> Self {
        RenderRegion {
            origin,
            dirty: [false; SECTIONS_PER_REGION],
            rebuilds: 0,
            cleanups: 0,
        }
    }

    fn idx(&self, sx: i32, sy: i32, sz: i32) -> Option<usize> {
        let lx = sx - self.origin.0;
        let ly = sy - self.origin.1;
        let lz = sz - self.origin.2;
        if (0..REGION_SECTIONS as i32).contains(&lx)
            && (0..REGION_SECTIONS as i32).contains(&ly)
            && (0..REGION_SECTIONS as i32).contains(&lz)
        {
            Some(lx as usize + REGION_SECTIONS * (lz as usize + REGION_SECTIONS * ly as usize))
        } else {
            None
        }
    }

    pub fn mark_dirty(&mut self, sx: i32, sy: i32, sz: i32) -> bool {
        match self.idx(sx, sy, sz) {
            Some(i) => {
                let was_clean = !self.dirty[i];
                self.dirty[i] = true;
                if was_clean {
                    self.rebuilds += 1;
                }
                was_clean
            }
            None => false,
        }
    }

    pub fn is_dirty(&self, sx: i32, sy: i32, sz: i32) -> bool {
        self.idx(sx, sy, sz).map(|i| self.dirty[i]).unwrap_or(false)
    }

    pub fn dirty_count(&self) -> usize {
        self.dirty.iter().filter(|&&d| d).count()
    }

    pub fn is_empty(&self) -> bool {
        self.dirty_count() == 0
    }

    /// Take up to `max` dirty sections (lowest coords first) and clear them.
    pub fn take_dirty(&mut self, max: usize) -> Vec<(i32, i32, i32)> {
        let mut out = Vec::new();
        for i in 0..SECTIONS_PER_REGION {
            if out.len() >= max {
                break;
            }
            if self.dirty[i] {
                self.dirty[i] = false;
                self.cleanups += 1;
                let ly = i / (REGION_SECTIONS * REGION_SECTIONS);
                let rem = i % (REGION_SECTIONS * REGION_SECTIONS);
                let lz = rem / REGION_SECTIONS;
                let lx = rem % REGION_SECTIONS;
                out.push((
                    self.origin.0 + lx as i32,
                    self.origin.1 + ly as i32,
                    self.origin.2 + lz as i32,
                ));
            }
        }
        out
    }

    pub fn rebuilds(&self) -> u64 {
        self.rebuilds
    }

    pub fn cleanups(&self) -> u64 {
        self.cleanups
    }
}

/// World-level map of regions.
#[derive(Debug, Default)]
pub struct RegionSet {
    regions: std::collections::HashMap<(i32, i32, i32), RenderRegion>,
}

impl RegionSet {
    pub fn new() -> Self {
        RegionSet::default()
    }

    fn region_origin(section: (i32, i32, i32)) -> (i32, i32, i32) {
        let r = REGION_SECTIONS as i32;
        (
            section.0.div_euclid(r) * r,
            section.1.div_euclid(r) * r,
            section.2.div_euclid(r) * r,
        )
    }

    pub fn mark_dirty(&mut self, sx: i32, sy: i32, sz: i32) {
        let o = Self::region_origin((sx, sy, sz));
        self.regions
            .entry(o)
            .or_insert_with(|| RenderRegion::new(o))
            .mark_dirty(sx, sy, sz);
    }

    /// All dirty sections across all regions, up to `max`.
    pub fn take_dirty(&mut self, max: usize) -> Vec<(i32, i32, i32)> {
        let mut out = Vec::new();
        let origins: Vec<(i32, i32, i32)> = self.regions.keys().copied().collect();
        for o in origins {
            if out.len() >= max {
                break;
            }
            if let Some(r) = self.regions.get_mut(&o) {
                out.extend(r.take_dirty(max - out.len()));
            }
        }
        out
    }

    pub fn dirty_count(&self) -> usize {
        self.regions.values().map(|r| r.dirty_count()).sum()
    }

    pub fn region_count(&self) -> usize {
        self.regions.len()
    }

    /// Take up to `max` dirty sections ordered nearest-first to `cam`
    /// (chunk coords) — rebuilt in view order, like Sodium's scheduler.
    pub fn take_dirty_nearest(&mut self, max: usize, cam: (f64, f64)) -> Vec<(i32, i32, i32)> {
        let mut all = self.take_dirty(max * 4 + 64);
        all.sort_by_key(|s| {
            let dx = s.0 as f64 * 16.0 - cam.0;
            let dz = s.2 as f64 * 16.0 - cam.1;
            (dx * dx + dz * dz) as i64
        });
        all.truncate(max);
        all
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dirty_tracking_and_take() {
        let mut r = RenderRegion::new((0, 0, 0));
        assert!(r.mark_dirty(1, 2, 3));
        assert!(!r.mark_dirty(1, 2, 3), "second mark is a no-op");
        assert!(r.is_dirty(1, 2, 3));
        assert_eq!(r.dirty_count(), 1);
        let taken = r.take_dirty(10);
        assert_eq!(taken, vec![(1, 2, 3)]);
        assert!(r.is_empty());
        assert_eq!(r.rebuilds(), 1);
        assert_eq!(r.cleanups(), 1);
    }

    #[test]
    fn outside_region_is_ignored() {
        let mut r = RenderRegion::new((0, 0, 0));
        assert!(!r.mark_dirty(REGION_SECTIONS as i32, 0, 0));
        assert!(r.is_empty());
    }

    #[test]
    fn region_set_groups_by_origin() {
        let mut s = RegionSet::new();
        s.mark_dirty(0, 0, 0);
        s.mark_dirty(1, 0, 0);
        s.mark_dirty(REGION_SECTIONS as i32, 0, 0); // next region
        assert_eq!(s.region_count(), 2);
        assert_eq!(s.dirty_count(), 3);
        let taken = s.take_dirty(2);
        assert_eq!(taken.len(), 2);
        assert_eq!(s.dirty_count(), 1);
    }

    #[test]
    fn take_dirty_nearest_orders_by_distance() {
        let mut s = RegionSet::new();
        s.mark_dirty(10, 0, 0); // far from cam
        s.mark_dirty(1, 0, 0); // near
        s.mark_dirty(5, 0, 0); // mid
        let taken = s.take_dirty_nearest(2, (0.0, 0.0));
        assert_eq!(taken, vec![(1, 0, 0), (5, 0, 0)], "nearest first");
    }

    #[test]
    fn take_dirty_respects_max() {
        let mut r = RenderRegion::new((0, 0, 0));
        for i in 0..10 {
            r.mark_dirty(i % REGION_SECTIONS as i32, i / REGION_SECTIONS as i32, 0);
        }
        assert_eq!(r.dirty_count(), 10);
        assert_eq!(r.take_dirty(3).len(), 3);
        assert_eq!(r.dirty_count(), 7);
    }
}
