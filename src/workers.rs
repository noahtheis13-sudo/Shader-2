use rayon::prelude::*;

/// Parallel map that preserves input order (rayon collect keeps order).
/// Much cheaper than a hand-rolled Mutex-per-item worker pool.
pub fn map_parallel<T, R, F>(items: Vec<T>, f: F) -> Vec<R>
where
    T: Send,
    R: Send,
    F: Fn(T) -> R + Sync + Send,
{
    if items.is_empty() {
        return Vec::new();
    }
    items.into_par_iter().map(f).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parallel_map_matches_serial_and_keeps_order() {
        let items: Vec<i32> = (0..1000).collect();
        let par = map_parallel(items.clone(), |x| x * x + 1);
        let ser: Vec<i32> = items.iter().map(|&x| x * x + 1).collect();
        assert_eq!(par, ser);
    }

    #[test]
    fn empty_input() {
        let out: Vec<i32> = map_parallel(Vec::<i32>::new(), |x| x + 1);
        assert!(out.is_empty());
    }
}
