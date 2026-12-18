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

/// Parallel filter+map: keeps items where `pred` holds, maps the rest.
pub fn filter_map_parallel<T, R, P, F>(items: Vec<T>, pred: P, f: F) -> Vec<R>
where
    T: Send,
    R: Send,
    P: Fn(&T) -> bool + Sync + Send,
    F: Fn(T) -> R + Sync + Send,
{
    use rayon::prelude::*;
    items.into_par_iter().filter(|i| pred(i)).map(f).collect()
}

#[cfg(test)]
mod filter_map_tests {
    use super::*;

    #[test]
    fn filter_map_parallel_works() {
        let out = filter_map_parallel((0..100).collect::<Vec<i32>>(), |v| v % 2 == 0, |v| v * 10);
        assert_eq!(
            out,
            (0..100)
                .filter(|v| v % 2 == 0)
                .map(|v| v * 10)
                .collect::<Vec<_>>()
        );
    }
}
