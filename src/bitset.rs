#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct BitSet {
    words: Vec<u64>,
}

impl BitSet {
    pub fn new() -> Self {
        BitSet { words: Vec::new() }
    }

    pub fn with_capacity(bits: usize) -> Self {
        BitSet {
            words: vec![0; bits.div_ceil(64)],
        }
    }

    pub fn set(&mut self, i: usize) {
        let w = i / 64;
        if w >= self.words.len() {
            self.words.resize(w + 1, 0);
        }
        self.words[w] |= 1 << (i % 64);
    }

    pub fn get(&self, i: usize) -> bool {
        self.words
            .get(i / 64)
            .map(|w| w & (1 << (i % 64)) != 0)
            .unwrap_or(false)
    }

    pub fn count(&self) -> u32 {
        self.words.iter().map(|w| w.count_ones()).sum()
    }

    /// Iterate indices of set bits in ascending order.
    pub fn iter_set(&self) -> impl Iterator<Item = usize> + '_ {
        (0..self.words.len() * 64).filter(move |&i| self.get(i))
    }

    /// out |= other (grows out if needed)
    pub fn union_with(&mut self, other: &BitSet) {
        if other.words.len() > self.words.len() {
            self.words.resize(other.words.len(), 0);
        }
        for (i, &w) in other.words.iter().enumerate() {
            self.words[i] |= w;
        }
    }

    /// out &= other
    pub fn intersect_with(&mut self, other: &BitSet) {
        for (i, w) in self.words.iter_mut().enumerate() {
            *w &= other.words.get(i).copied().unwrap_or(0);
        }
    }

    pub fn clear(&mut self) {
        self.words.fill(0);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn set_get_count() {
        let mut b = BitSet::with_capacity(200);
        b.set(0);
        b.set(63);
        b.set(64);
        b.set(199);
        assert!(b.get(0) && b.get(63) && b.get(64) && b.get(199));
        assert!(!b.get(1) && !b.get(198));
        assert_eq!(b.count(), 4);
        b.clear();
        assert_eq!(b.count(), 0);
    }
}

#[cfg(test)]
mod ops_tests {
    use super::*;

    #[test]
    fn union_and_intersect() {
        let mut a = BitSet::with_capacity(128);
        let mut b = BitSet::with_capacity(128);
        a.set(1);
        a.set(70);
        b.set(70);
        b.set(100);
        a.union_with(&b);
        assert!(a.get(1) && a.get(70) && a.get(100));
        a.intersect_with(&b);
        assert!(!a.get(1) && a.get(70) && a.get(100));
    }

    #[test]
    fn iter_set_ascending() {
        let mut b = BitSet::with_capacity(200);
        b.set(5);
        b.set(130);
        b.set(64);
        let v: Vec<usize> = b.iter_set().collect();
        assert_eq!(v, vec![5, 64, 130]);
    }
}
