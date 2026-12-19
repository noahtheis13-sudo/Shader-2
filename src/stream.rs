use std::cmp::Ordering;
use std::collections::BinaryHeap;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ChunkRequest {
    pub x: i32,
    pub z: i32,
    pub dist_sq: i64,
}

impl Ord for ChunkRequest {
    fn cmp(&self, other: &Self) -> Ordering {
        other.dist_sq.cmp(&self.dist_sq)
    }
}

impl PartialOrd for ChunkRequest {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

pub struct ChunkStreamer {
    queue: BinaryHeap<ChunkRequest>,
    center: (i32, i32),
    prev_center: (i32, i32),
}

impl ChunkStreamer {
    pub fn new(center_x: i32, center_z: i32) -> Self {
        ChunkStreamer {
            queue: BinaryHeap::new(),
            center: (center_x, center_z),
            prev_center: (center_x, center_z),
        }
    }

    pub fn set_center(&mut self, x: i32, z: i32) {
        self.prev_center = self.center;
        self.center = (x, z);
    }

    /// Movement velocity in chunks/tick since the last set_center call.
    pub fn velocity(&self) -> (f64, f64) {
        (
            (self.center.0 - self.prev_center.0) as f64,
            (self.center.1 - self.prev_center.1) as f64,
        )
    }

    /// Predictive prefetch: request the ring of chunks `ahead` steps in the
    /// current movement direction so the world streams in before you arrive
    /// (kills the "chunk pop-in hitch" — a classic 1% low source).
    pub fn prefetch_ahead(&mut self, radius: i32, ahead: i32) {
        if radius <= 0 || ahead <= 0 {
            return;
        }
        let (vx, vz) = self.velocity();
        let len = (vx * vx + vz * vz).sqrt();
        let (dx, dz) = if len > 1e-9 {
            (vx / len, vz / len)
        } else {
            (0.0, 0.0)
        };
        let ahead_x = self.center.0 + (dx * ahead as f64).round() as i32;
        let ahead_z = self.center.1 + (dz * ahead as f64).round() as i32;
        for ox in -radius..=radius {
            for oz in -radius..=radius {
                if ox * ox + oz * oz <= radius * radius {
                    // chunks closer to the movement axis get a priority boost
                    let along = (ox as f64 * dx + oz as f64 * dz).max(0.0);
                    let boost = (along * along * 4.0) as i64;
                    self.request_boosted(ahead_x + ox, ahead_z + oz, boost);
                }
            }
        }
    }

    /// Weighted priority score: nearer chunks and older requests win;
    /// `dir_boost` rewards chunks along the movement axis.
    /// Lower score = higher priority.
    pub fn score(&self, x: i32, z: i32, dir_boost: f64, now: u64, requested_at: u64) -> f64 {
        let dx = x - self.center.0;
        let dz = z - self.center.1;
        let dist = ((dx as f64) * (dx as f64) + (dz as f64) * (dz as f64)).sqrt();
        let age = now.saturating_sub(requested_at) as f64;
        dist - age * 0.5 - dir_boost
    }

    /// Request with a priority boost: chunks in the movement direction get a
    /// smaller effective distance, so they load first.
    pub fn request_boosted(&mut self, x: i32, z: i32, boost: i64) {
        let dx = x - self.center.0;
        let dz = z - self.center.1;
        let d2 = (dx as i64) * (dx as i64) + (dz as i64) * (dz as i64);
        self.queue.push(ChunkRequest {
            x,
            z,
            dist_sq: (d2 - boost).max(0),
        });
    }

    /// Drop all queued requests inside the given rectangle (e.g. chunks that
    /// were unloaded server-side and must not be built).
    pub fn cancel_region(&mut self, x0: i32, z0: i32, x1: i32, z1: i32) {
        let (lo_x, hi_x) = (x0.min(x1), x0.max(x1));
        let (lo_z, hi_z) = (z0.min(z1), z0.max(z1));
        let kept: Vec<ChunkRequest> = self
            .queue
            .drain()
            .filter(|r| !(r.x >= lo_x && r.x <= hi_x && r.z >= lo_z && r.z <= hi_z))
            .collect();
        for r in kept {
            self.queue.push(r);
        }
    }

    /// Drop queued requests farther than `radius` from the current center —
    /// avoids wasting work on chunks the player has already left behind.
    pub fn retain_within(&mut self, radius: i32) {
        let r2 = (radius as i64) * (radius as i64);
        let kept: Vec<ChunkRequest> = self
            .queue
            .drain()
            .filter(|r| {
                let dx = (r.x - self.center.0) as i64;
                let dz = (r.z - self.center.1) as i64;
                dx * dx + dz * dz <= r2
            })
            .collect();
        for r in kept {
            self.queue.push(r);
        }
    }

    pub fn request(&mut self, x: i32, z: i32) {
        let dx = x - self.center.0;
        let dz = z - self.center.1;
        self.queue.push(ChunkRequest {
            x,
            z,
            dist_sq: (dx as i64) * (dx as i64) + (dz as i64) * (dz as i64),
        });
    }

    /// How many queued requests are still within `radius` of the center —
    /// a simple prefetch hit indicator (higher = prefetch is working).
    pub fn in_range_ratio(&self, radius: i32) -> f64 {
        if self.queue.is_empty() {
            return 1.0;
        }
        let r2 = (radius as i64) * (radius as i64);
        let inside = self
            .queue
            .iter()
            .filter(|r| {
                let dx = r.x - self.center.0;
                let dz = r.z - self.center.1;
                (dx as i64) * (dx as i64) + (dz as i64) * (dz as i64) <= r2
            })
            .count();
        inside as f64 / self.queue.len() as f64
    }

    /// Pop the best request by weighted score (distance - age - dir boost).
    /// `now` is a monotonically increasing tick counter.
    pub fn pop_best(&mut self, now: u64) -> Option<ChunkRequest> {
        if self.queue.is_empty() {
            return None;
        }
        let mut items: Vec<ChunkRequest> = self.queue.drain().collect();
        let mut best = 0;
        let mut best_score = f64::INFINITY;
        for (i, r) in items.iter().enumerate() {
            let sc = self.score(r.x, r.z, 0.0, now, 0);
            if sc < best_score {
                best_score = sc;
                best = i;
            }
        }
        let best_item = items.remove(best);
        for r in items {
            self.queue.push(r);
        }
        Some(best_item)
    }

    pub fn len(&self) -> usize {
        self.queue.len()
    }

    pub fn is_empty(&self) -> bool {
        self.queue.is_empty()
    }

    /// Drain up to `max` requests in weighted-score order (best first).
    pub fn drain_best(&mut self, max: usize, now: u64) -> Vec<ChunkRequest> {
        let mut out = Vec::new();
        while out.len() < max {
            match self.pop_best(now) {
                Some(r) => out.push(r),
                None => break,
            }
        }
        out
    }

    pub fn pop_nearest(&mut self) -> Option<ChunkRequest> {
        self.queue.pop()
    }

    pub fn pop_batch(&mut self, n: usize) -> Vec<ChunkRequest> {
        (0..n).map_while(|_| self.queue.pop()).collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pops_in_distance_order() {
        let mut s = ChunkStreamer::new(0, 0);
        s.request(5, 5);
        s.request(1, 0);
        s.request(0, 2);
        let batch = s.pop_batch(3);
        assert_eq!(batch[0].dist_sq, 1);
        assert_eq!(batch[1].dist_sq, 4);
        assert_eq!(batch[2].dist_sq, 50);
    }

    #[test]
    fn prefetch_ahead_requests_in_movement_direction() {
        let mut s = ChunkStreamer::new(0, 0);
        s.set_center(1, 0); // moving +x
        s.prefetch_ahead(1, 3); // expect chunks around (4, 0)
        let batch = s.pop_batch(100);
        assert!(batch.iter().any(|r| r.x == 4 && r.z == 0));
        assert!(batch.iter().any(|r| r.x == 3 && r.z == 0));
        assert!(!batch.iter().any(|r| r.x == -3));
    }

    #[test]
    fn prefetch_without_movement_stays_at_center() {
        let mut s = ChunkStreamer::new(10, 10);
        s.set_center(10, 10); // no movement
        s.prefetch_ahead(1, 5);
        let batch = s.pop_batch(100);
        assert!(batch
            .iter()
            .all(|r| (r.x - 10).abs() <= 1 && (r.z - 10).abs() <= 1));
    }

    #[test]
    fn boosted_requests_pop_first() {
        let mut s = ChunkStreamer::new(0, 0);
        s.request(10, 0); // dist 100
        s.request_boosted(10, 0, 99); // effective dist 1
        assert_eq!(s.pop_nearest().unwrap().dist_sq, 1);
    }

    #[test]
    fn drain_best_order() {
        let mut s = ChunkStreamer::new(0, 0);
        s.request(50, 0);
        s.request(3, 0);
        s.request(20, 0);
        let drained = s.drain_best(2, 0);
        assert_eq!(drained[0].x, 3);
        assert_eq!(drained[1].x, 20);
        assert_eq!(s.len(), 1);
    }

    #[test]
    fn pop_best_returns_nearest() {
        let mut s = ChunkStreamer::new(0, 0);
        s.request(50, 0);
        s.request(3, 0);
        s.request(20, 0);
        assert_eq!(s.pop_best(0).unwrap().x, 3);
        assert_eq!(s.pop_best(0).unwrap().x, 20);
    }

    #[test]
    fn in_range_ratio() {
        let mut s = ChunkStreamer::new(0, 0);
        s.request(1, 0);
        s.request(2, 0);
        s.request(100, 100);
        let r = s.in_range_ratio(10);
        assert!((r - 2.0 / 3.0).abs() < 1e-9);
        assert_eq!(ChunkStreamer::new(0, 0).in_range_ratio(10), 1.0);
    }

    #[test]
    fn weighted_score_prefers_near_and_old() {
        let s = ChunkStreamer::new(0, 0);
        let near = s.score(2, 0, 0.0, 100, 0); // dist 2, age 100
        let far = s.score(50, 0, 0.0, 100, 0); // dist 50
        assert!(near < far, "nearer chunk has better (lower) score");
        let old = s.score(10, 0, 0.0, 1000, 0);
        let young = s.score(10, 0, 0.0, 10, 0);
        assert!(old < young, "older request wins at same distance");
        let boosted = s.score(10, 0, 8.0, 10, 0);
        assert!(boosted < young, "direction boost improves score");
    }

    #[test]
    fn cancel_region_removes_only_inside() {
        let mut s = ChunkStreamer::new(0, 0);
        s.request(1, 1);
        s.request(2, 2);
        s.request(50, 50);
        s.cancel_region(0, 0, 3, 3);
        assert_eq!(s.len(), 1);
        assert_eq!(s.pop_nearest().unwrap().x, 50);
    }

    #[test]
    fn retain_within_drops_far_requests() {
        let mut s = ChunkStreamer::new(0, 0);
        s.request(1, 0);
        s.request(50, 50);
        s.retain_within(4);
        assert_eq!(s.len(), 1);
        assert_eq!(s.pop_nearest().unwrap().x, 1);
    }

    #[test]
    fn batch_respects_queue_size() {
        let mut s = ChunkStreamer::new(0, 0);
        s.request(3, 0);
        s.request(9, 9);
        assert_eq!(s.pop_batch(10).len(), 2);
        assert!(s.is_empty());
    }
}
