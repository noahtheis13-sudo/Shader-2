use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};

pub fn map_parallel<T, R, F>(items: Vec<T>, f: F) -> Vec<R>
where
    T: Send,
    R: Send,
    F: Fn(T) -> R + Sync,
{
    let n = items.len();
    if n == 0 {
        return Vec::new();
    }
    let workers = std::thread::available_parallelism()
        .map(|w| w.get())
        .unwrap_or(4)
        .min(n);
    let items: Vec<Mutex<Option<T>>> = items.into_iter().map(|x| Mutex::new(Some(x))).collect();
    let items = Arc::new(items);
    let results: Vec<Mutex<Option<R>>> = (0..n).map(|_| Mutex::new(None)).collect();
    let results = Arc::new(results);
    let next = Arc::new(AtomicUsize::new(0));
    let f = &f;
    std::thread::scope(|s| {
        for _ in 0..workers {
            let items = Arc::clone(&items);
            let results = Arc::clone(&results);
            let next = Arc::clone(&next);
            s.spawn(move || loop {
                let i = next.fetch_add(1, Ordering::Relaxed);
                if i >= n {
                    break;
                }
                let item = items[i].lock().unwrap().take();
                if let Some(item) = item {
                    let r = f(item);
                    *results[i].lock().unwrap() = Some(r);
                }
            });
        }
    });
    Arc::try_unwrap(results)
        .unwrap_or_else(|_| unreachable!())
        .into_iter()
        .map(|m| m.into_inner().unwrap().unwrap())
        .collect()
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
