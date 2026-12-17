use crate::stats::RollingStats;
use std::collections::HashMap;
use std::sync::Mutex;
use std::time::Instant;

static PROFILES: Mutex<Option<HashMap<String, RollingStats>>> = Mutex::new(None);

pub fn profile<T>(name: &str, f: impl FnOnce() -> T) -> T {
    let start = Instant::now();
    let r = f();
    let ms = start.elapsed().as_secs_f64() * 1000.0;
    let mut lock = PROFILES.lock().unwrap();
    let map = lock.get_or_insert_with(HashMap::new);
    map.entry(name.to_string()).or_default().record(ms);
    r
}

pub fn report() -> String {
    let lock = PROFILES.lock().unwrap();
    let mut lines: Vec<String> = lock
        .as_ref()
        .map(|m| {
            let mut v: Vec<_> = m.iter().collect();
            v.sort_by(|a, b| a.0.cmp(b.0));
            v.iter()
                .map(|(k, s)| {
                    format!(
                        "{}: n={} avg={:.3}ms max={:.3}ms",
                        k,
                        s.count(),
                        s.avg(),
                        s.max()
                    )
                })
                .collect()
        })
        .unwrap_or_default();
    if lines.is_empty() {
        lines.push("(no samples)".to_string());
    }
    lines.join("\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn profile_records_samples() {
        profile("test_op", || 1 + 1);
        profile("test_op", || 2 + 2);
        let r = report();
        assert!(
            r.contains("test_op"),
            "report should contain test_op: {}",
            r
        );
        assert!(r.contains("n=2"));
    }
}
