//! Mini profiler with hierarchical scopes: `scope("chunk", || ...)` nests,
//! and the report renders a tree with per-node n/avg/max so hotspots are
//! visible at a glance (which subsystem, at which depth, costs the time).

use crate::stats::RollingStats;
use std::collections::HashMap;
use std::sync::Mutex;
use std::time::Instant;

struct ProfilerState {
    flat: HashMap<String, RollingStats>,
    stack: Vec<String>,
    tree: HashMap<String, RollingStats>,
}

static PROFILER: Mutex<Option<ProfilerState>> = Mutex::new(None);

fn with_state<R>(f: impl FnOnce(&mut ProfilerState) -> R) -> R {
    let mut lock = PROFILER.lock().unwrap();
    let state = lock.get_or_insert_with(|| ProfilerState {
        flat: HashMap::new(),
        stack: Vec::new(),
        tree: HashMap::new(),
    });
    f(state)
}

/// Time a flat named operation.
pub fn profile<T>(name: &str, f: impl FnOnce() -> T) -> T {
    let start = Instant::now();
    let r = f();
    let ms = start.elapsed().as_secs_f64() * 1000.0;
    with_state(|s| {
        s.flat.entry(name.to_string()).or_default().record(ms);
    });
    r
}

/// Time a named scope; nests via the internal stack and accumulates into a
/// tree keyed by the full path ("chunk/mesh").
pub fn scope<T>(name: &str, f: impl FnOnce() -> T) -> T {
    let start = Instant::now();
    with_state(|s| s.stack.push(name.to_string()));
    let r = f();
    let ms = start.elapsed().as_secs_f64() * 1000.0;
    with_state(|s| {
        let name = s.stack.pop().unwrap_or_default();
        let path = if s.stack.is_empty() {
            name.clone()
        } else {
            format!("{}/{}", s.stack.join("/"), name)
        };
        s.tree.entry(path).or_default().record(ms);
    });
    r
}

pub fn report() -> String {
    with_state(|s| {
        let mut lines: Vec<String> = s
            .flat
            .iter()
            .map(|(k, v)| (k.clone(), v))
            .collect::<Vec<_>>()
            .into_iter()
            .map(|(k, v)| {
                format!(
                    "{}: n={} avg={:.3}ms max={:.3}ms",
                    k,
                    v.count(),
                    v.avg(),
                    v.max()
                )
            })
            .collect();
        lines.sort();
        if lines.is_empty() {
            lines.push("(no samples)".to_string());
        }
        lines.join("\n")
    })
}

/// Tree report: one indented line per scope path with n/avg/max.
pub fn report_tree() -> String {
    with_state(|s| {
        let mut lines: Vec<String> = s
            .tree
            .iter()
            .map(|(path, v)| {
                let depth = path.matches('/').count();
                let leaf = path.rsplit('/').next().unwrap_or(path);
                format!(
                    "{}{}: n={} avg={:.3}ms max={:.3}ms",
                    "  ".repeat(depth),
                    leaf,
                    v.count(),
                    v.avg(),
                    v.max()
                )
            })
            .collect();
        lines.sort();
        if lines.is_empty() {
            lines.push("(no samples)".to_string());
        }
        lines.join("\n")
    })
}

pub fn reset() {
    with_state(|s| {
        s.flat.clear();
        s.stack.clear();
        s.tree.clear();
    });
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

    #[test]
    fn nested_scopes_build_tree_paths() {
        reset();
        scope("chunk", || {
            scope("mesh", || 1 + 1);
            scope("light", || 2 + 2);
        });
        let r = report_tree();
        assert!(
            r.contains("chunk:"),
            "tree should contain chunk root: {}",
            r
        );
        assert!(r.contains("  mesh:"), "nested mesh leaf: {}", r);
        assert!(r.contains("  light:"), "nested light leaf: {}", r);
        assert!(
            r.contains("chunk:"),
            "tree should contain chunk root: {}",
            r
        );
    }

    #[test]
    fn reset_clears_everything() {
        profile("x", || 1);
        scope("y", || 1);
        reset();
        assert_eq!(report(), "(no samples)");
        assert_eq!(report_tree(), "(no samples)");
    }
}

/// Render the flat report as text lines sorted by total time (hottest first):
/// `name  n=..  avg=..ms  max=..ms  total=..ms`.
pub fn report_sorted() -> Vec<String> {
    with_state(|s| {
        let mut rows: Vec<(String, usize, f64, f64, f64)> = s
            .flat
            .iter()
            .map(|(k, st)| {
                let n = st.count();
                let avg = st.avg();
                (k.clone(), n, avg, st.max(), avg * n as f64)
            })
            .collect();
        rows.sort_by(|a, b| b.4.partial_cmp(&a.4).unwrap_or(std::cmp::Ordering::Equal));
        rows.into_iter()
            .map(|(k, n, avg, max, total)| {
                format!("{k}  n={n}  avg={avg:.3}ms  max={max:.3}ms  total={total:.1}ms")
            })
            .collect()
    })
}

#[cfg(test)]
mod report_tests {
    use super::*;

    #[test]
    fn report_sorted_hottest_first() {
        let tag = std::process::id();
        profile(&format!("probe_{tag}"), || {
            std::thread::sleep(std::time::Duration::from_millis(1))
        });
        let r = report_sorted();
        assert!(r.iter().any(|l| l.starts_with(&format!("probe_{tag}"))));
        // totals must be non-increasing (sorted hottest first)
        let totals: Vec<f64> = r
            .iter()
            .filter_map(|l| {
                l.split("total=")
                    .nth(1)
                    .and_then(|t| t.trim_end_matches("ms").parse().ok())
            })
            .collect();
        assert!(
            totals.windows(2).all(|w| w[0] >= w[1]),
            "not sorted: {totals:?}"
        );
    }
}
