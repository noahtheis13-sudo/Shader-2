pub struct Arena {
    buf: Vec<u8>,
    used: usize,
}

impl Default for Arena {
    fn default() -> Self {
        Self::new()
    }
}

impl Arena {
    pub fn new() -> Self {
        Arena {
            buf: Vec::with_capacity(64 * 1024),
            used: 0,
        }
    }

    pub fn alloc(&mut self, size: usize, align: usize) -> Option<*mut u8> {
        let align = align.max(1);
        let start = self.used.div_ceil(align) * align;
        let end = start.checked_add(size)?;
        if end > self.buf.len() {
            self.buf.resize(end.max(self.buf.len() * 2), 0);
        }
        self.used = end;
        Some(unsafe { self.buf.as_mut_ptr().add(start) })
    }

    /// Allocate raw bytes (no zeroing) — for hot per-frame scratch buffers.
    pub fn alloc_bytes(&mut self, size: usize) -> Option<&mut [u8]> {
        let p = self.alloc(size, 1)?;
        Some(unsafe { std::slice::from_raw_parts_mut(p, size) })
    }

    /// Drop all unused capacity beyond `used`.
    pub fn shrink(&mut self) {
        self.buf
            .truncate(self.used.max(self.buf.len().min(self.used)));
        self.buf.shrink_to_fit();
    }

    pub fn alloc_slice<T: Copy + Default>(&mut self, n: usize) -> Option<&mut [T]> {
        let size = n.checked_mul(std::mem::size_of::<T>())?;
        let ptr = self.alloc(size, std::mem::align_of::<T>())?;
        let slice = unsafe { std::slice::from_raw_parts_mut(ptr as *mut T, n) };
        for v in slice.iter_mut() {
            *v = T::default();
        }
        Some(slice)
    }

    pub fn reset(&mut self) {
        self.used = 0;
    }

    pub fn used(&self) -> usize {
        self.used
    }

    pub fn capacity(&self) -> usize {
        self.buf.len()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn alloc_and_reset_reuses_memory() {
        let mut a = Arena::new();
        let p1 = a.alloc(128, 8).unwrap();
        assert!(a.used() >= 128);
        a.reset();
        assert_eq!(a.used(), 0);
        let p2 = a.alloc(128, 8).unwrap();
        assert_eq!(p1, p2, "after reset the same memory should be reused");
    }

    #[test]
    fn alloc_bytes_and_shrink() {
        let mut a = Arena::new();
        let b = a.alloc_bytes(256).unwrap();
        assert_eq!(b.len(), 256);
        let used_before = a.used();
        a.reset();
        a.shrink();
        assert!(a.capacity() <= used_before.max(1));
    }

    #[test]
    fn alloc_slice_zeroes() {
        let mut a = Arena::new();
        let s = a.alloc_slice::<u32>(16).unwrap();
        assert!(s.iter().all(|&v| v == 0));
        assert_eq!(s.len(), 16);
    }

    #[test]
    fn grows_on_demand() {
        let mut a = Arena::new();
        let cap0 = a.capacity();
        a.alloc(256 * 1024, 1).unwrap();
        assert!(a.capacity() >= 256 * 1024);
        assert!(a.capacity() > cap0);
    }
}
