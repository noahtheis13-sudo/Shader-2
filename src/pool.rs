//! Object/buffer pooling: mesh building allocates fresh Vecs per chunk and
//! drops them — that is GC/allocator churn and a source of frame spikes.
//! A pool reuses the allocations instead.

/// Generic object pool with a free list.
#[derive(Debug, Default)]
pub struct Pool<T> {
    free: Vec<T>,
    created: u64,
    reused: u64,
}

impl<T> Pool<T> {
    pub fn new() -> Self {
        Pool {
            free: Vec::new(),
            created: 0,
            reused: 0,
        }
    }

    /// Pre-allocate `n` slots worth of capacity in the free list.
    pub fn with_capacity(n: usize) -> Self {
        Pool {
            free: Vec::with_capacity(n),
            created: 0,
            reused: 0,
        }
    }

    /// Acquire an object: reuses a pooled one or calls `make`.
    pub fn acquire(&mut self, make: impl FnOnce() -> T) -> T {
        if let Some(v) = self.free.pop() {
            self.reused += 1;
            v
        } else {
            self.created += 1;
            make()
        }
    }

    /// Return an object to the pool (call `reset` on it first if needed).
    pub fn release(&mut self, mut v: T, reset: impl FnOnce(&mut T)) {
        reset(&mut v);
        self.free.push(v);
    }

    pub fn free_len(&self) -> usize {
        self.free.len()
    }

    pub fn created(&self) -> u64 {
        self.created
    }

    pub fn reused(&self) -> u64 {
        self.reused
    }

    /// Share of acquisitions served from the pool (0..=1).
    pub fn reuse_ratio(&self) -> f64 {
        let total = self.created + self.reused;
        if total == 0 {
            0.0
        } else {
            self.reused as f64 / total as f64
        }
    }
}

/// Byte-buffer pool that keeps capacity across uses (for vertex/index data).
#[derive(Debug, Default)]
pub struct BufPool {
    free: Vec<Vec<u8>>,
    created: u64,
    reused: u64,
}

impl BufPool {
    pub fn new() -> Self {
        BufPool {
            free: Vec::new(),
            created: 0,
            reused: 0,
        }
    }

    /// Get a cleared buffer with at least `min_capacity` bytes.
    pub fn acquire(&mut self, min_capacity: usize) -> Vec<u8> {
        for i in 0..self.free.len() {
            if self.free[i].capacity() >= min_capacity {
                let mut b = self.free.swap_remove(i);
                b.clear();
                self.reused += 1;
                return b;
            }
        }
        self.created += 1;
        Vec::with_capacity(min_capacity)
    }

    /// Return a buffer; its capacity is kept for the next acquire.
    pub fn release(&mut self, mut b: Vec<u8>) {
        b.clear();
        self.free.push(b);
    }

    pub fn free_len(&self) -> usize {
        self.free.len()
    }

    pub fn reused(&self) -> u64 {
        self.reused
    }

    /// Fraction of acquisitions served from the pool (0..=1).
    pub fn reuse_ratio(&self) -> f64 {
        let total = self.reused + self.created;
        if total == 0 {
            0.0
        } else {
            self.reused as f64 / total as f64
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pool_reuses_objects() {
        let mut p: Pool<Vec<u32>> = Pool::new();
        let v = p.acquire(Vec::new);
        p.release(v, |v| v.clear());
        let v2 = p.acquire(Vec::new);
        assert_eq!(p.reused(), 1);
        assert_eq!(p.created(), 1);
        assert!((p.reuse_ratio() - 0.5).abs() < 1e-9);
        drop(v2);
    }

    #[test]
    fn buf_pool_keeps_capacity() {
        let mut p = BufPool::new();
        let mut b = p.acquire(1024);
        b.extend_from_slice(&[7u8; 512]);
        p.release(b);
        let b2 = p.acquire(512);
        assert!(b2.capacity() >= 1024);
        assert!(b2.is_empty());
        assert_eq!(p.reused(), 1);
    }

    #[test]
    fn buf_pool_creates_when_too_small() {
        let mut p = BufPool::new();
        let small = p.acquire(16);
        p.release(small);
        let b = p.acquire(4096);
        assert!(b.capacity() >= 4096);
    }
}
