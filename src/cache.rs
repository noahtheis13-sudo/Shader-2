//! Bounded LRU cache with hit/miss statistics — used for mesh/quad caches
//! where an unbounded HashMap would grow forever as the player moves.

use std::collections::{HashMap, VecDeque};
use std::hash::Hash;

#[derive(Debug, Clone)]
pub struct LruCache<K: Eq + Hash + Clone, V> {
    map: HashMap<K, V>,
    order: VecDeque<K>,
    capacity: usize,
    hits: u64,
    misses: u64,
    evictions: u64,
    sizes: HashMap<K, usize>,
    current_bytes: usize,
}

impl<K: Eq + Hash + Clone, V> LruCache<K, V> {
    pub fn new(capacity: usize) -> Self {
        LruCache {
            map: HashMap::new(),
            order: VecDeque::new(),
            capacity: capacity.max(1),
            hits: 0,
            misses: 0,
            evictions: 0,
            sizes: HashMap::new(),
            current_bytes: 0,
        }
    }

    pub fn capacity(&self) -> usize {
        self.capacity
    }

    pub fn len(&self) -> usize {
        self.map.len()
    }

    pub fn is_empty(&self) -> bool {
        self.map.is_empty()
    }

    pub fn hits(&self) -> u64 {
        self.hits
    }

    pub fn misses(&self) -> u64 {
        self.misses
    }

    pub fn evictions(&self) -> u64 {
        self.evictions
    }

    /// Hit ratio in 0..=1 (0 when no lookups yet).
    pub fn hit_ratio(&self) -> f64 {
        let total = self.hits + self.misses;
        if total == 0 {
            0.0
        } else {
            self.hits as f64 / total as f64
        }
    }

    pub fn contains(&self, key: &K) -> bool {
        self.map.contains_key(key)
    }

    /// Look up a key, marking it as most-recently-used. Counts hit/miss.
    pub fn get(&mut self, key: &K) -> Option<&V> {
        if self.map.contains_key(key) {
            self.hits += 1;
            if let Some(pos) = self.order.iter().position(|k| k == key) {
                self.order.remove(pos);
            }
            self.order.push_back(key.clone());
            self.map.get(key)
        } else {
            self.misses += 1;
            None
        }
    }

    /// Insert a key/value, evicting the least-recently-used entry when full.
    pub fn insert(&mut self, key: K, value: V) {
        self.insert_sized(key, value, 0);
    }

    /// Insert with a known byte size (for byte-capped operation).
    pub fn insert_sized(&mut self, key: K, value: V, bytes: usize) {
        if self.map.contains_key(&key) {
            self.current_bytes = self
                .current_bytes
                .saturating_sub(self.sizes.get(&key).copied().unwrap_or(0));
            if let Some(pos) = self.order.iter().position(|k| k == &key) {
                self.order.remove(pos);
            }
            self.order.push_back(key.clone());
            self.sizes.insert(key.clone(), bytes);
            self.map.insert(key, value);
            self.current_bytes += bytes;
            return;
        }
        if self.map.len() >= self.capacity {
            if let Some(oldest) = self.order.pop_front() {
                self.map.remove(&oldest);
                self.current_bytes = self
                    .current_bytes
                    .saturating_sub(self.sizes.remove(&oldest).unwrap_or(0));
                self.evictions += 1;
            }
        }
        self.order.push_back(key.clone());
        self.map.insert(key.clone(), value);
        self.sizes.insert(key, bytes);
        self.current_bytes += bytes;
    }

    /// Get-or-insert: runs `make` only on a miss.
    pub fn get_or_insert_with(&mut self, key: K, make: impl FnOnce() -> V) -> &V {
        if !self.map.contains_key(&key) {
            self.misses += 1;
            self.insert(key.clone(), make());
        } else {
            self.hits += 1;
            if let Some(pos) = self.order.iter().position(|k| k == &key) {
                self.order.remove(pos);
            }
            self.order.push_back(key.clone());
        }
        self.map.get(&key).unwrap()
    }

    /// Insert only if the value fits the byte budget; evicts LRU entries until
    /// it fits. Returns true if inserted.
    pub fn insert_capped(
        &mut self,
        key: K,
        value: V,
        value_bytes: usize,
        byte_budget: usize,
    ) -> bool {
        if self.map.contains_key(&key) {
            return true;
        }
        self.insert_sized(key, value, value_bytes);
        while self.current_bytes > byte_budget && self.order.len() > 1 {
            if let Some(oldest) = self.order.pop_front() {
                self.map.remove(&oldest);
                self.current_bytes = self
                    .current_bytes
                    .saturating_sub(self.sizes.remove(&oldest).unwrap_or(0));
                self.evictions += 1;
            }
        }
        !self.map.is_empty() && self.current_bytes <= byte_budget
    }

    pub fn current_bytes(&self) -> usize {
        self.current_bytes
    }

    pub fn clear(&mut self) {
        self.map.clear();
        self.order.clear();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn basic_get_insert() {
        let mut c: LruCache<u64, String> = LruCache::new(2);
        c.insert(1, "a".to_string());
        assert_eq!(c.get(&1).map(|s| s.as_str()), Some("a"));
        assert_eq!(c.hits(), 1);
        assert_eq!(c.get(&2), None);
        assert_eq!(c.misses(), 1);
    }

    #[test]
    fn evicts_least_recently_used() {
        let mut c: LruCache<u64, u64> = LruCache::new(2);
        c.insert(1, 10);
        c.insert(2, 20);
        c.get(&1); // 1 now most-recent; 2 is oldest
        c.insert(3, 30); // evicts 2
        assert!(c.contains(&1));
        assert!(!c.contains(&2));
        assert!(c.contains(&3));
        assert_eq!(c.evictions(), 1);
    }

    #[test]
    fn hit_ratio() {
        let mut c: LruCache<u64, u64> = LruCache::new(4);
        c.insert(1, 1);
        c.get(&1);
        c.get(&1);
        c.get(&9);
        assert!((c.hit_ratio() - 2.0 / 3.0).abs() < 1e-9);
    }

    #[test]
    fn get_or_insert_builds_once() {
        let mut c: LruCache<u64, u64> = LruCache::new(4);
        let mut builds = 0;
        let v1 = *c.get_or_insert_with(7, || {
            builds += 1;
            42
        });
        let v2 = *c.get_or_insert_with(7, || {
            builds += 1;
            99
        });
        assert_eq!(v1, 42);
        assert_eq!(v2, 42);
        assert_eq!(builds, 1);
    }

    #[test]
    fn capacity_at_least_one() {
        let mut c: LruCache<u64, u64> = LruCache::new(0);
        c.insert(1, 1);
        c.insert(2, 2);
        assert_eq!(c.len(), 1);
    }
}

#[cfg(test)]
mod byte_cap_tests {
    use super::*;

    #[test]
    fn byte_cap_evicts_lru_until_fits() {
        let mut c: LruCache<u32, Vec<u8>> = LruCache::new(100);
        c.insert_capped(1, vec![0u8; 100], 100, 250);
        c.insert_capped(2, vec![0u8; 100], 100, 250);
        c.insert_capped(3, vec![0u8; 100], 100, 250); // 300 > 250 -> evict oldest (1)
        assert!(!c.contains(&1));
        assert!(c.contains(&2) && c.contains(&3));
        assert!(c.current_bytes() <= 250);
    }
}
