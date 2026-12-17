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
}

impl ChunkStreamer {
    pub fn new(center_x: i32, center_z: i32) -> Self {
        ChunkStreamer {
            queue: BinaryHeap::new(),
            center: (center_x, center_z),
        }
    }

    pub fn set_center(&mut self, x: i32, z: i32) {
        self.center = (x, z);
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

    pub fn len(&self) -> usize {
        self.queue.len()
    }

    pub fn is_empty(&self) -> bool {
        self.queue.is_empty()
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
    fn batch_respects_queue_size() {
        let mut s = ChunkStreamer::new(0, 0);
        s.request(3, 0);
        s.request(9, 9);
        assert_eq!(s.pop_batch(10).len(), 2);
        assert!(s.is_empty());
    }
}
