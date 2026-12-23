//! F3 debug overlay lines contributed by RustPerf (rendered in the same
//! style as vanilla F3: "§" color codes, aligned key: value lines).
//! The Java bridge reads these via JNI and draws them under the vanilla
//! debug screen; everything here is pure Rust and unit-tested.

/// One line of the overlay: text with optional §-color prefix.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DebugLine {
    pub text: String,
}

impl DebugLine {
    pub fn plain(s: impl Into<String>) -> Self {
        DebugLine { text: s.into() }
    }
    pub fn colored(color: &str, s: impl Into<String>) -> Self {
        DebugLine {
            text: format!("§{}{}", color, s.into()),
        }
    }
}

/// Snapshot of everything the overlay shows.
#[derive(Debug, Clone, Default)]
pub struct DebugSnapshot {
    pub fps: f32,
    pub one_percent_low: f32,
    pub p99_ms: f32,
    pub p95_ms: f32,
    pub chunks_total: u32,
    pub chunks_visible: u32,
    pub entities_total: usize,
    pub entities_visible: usize,
    pub entities_occlusion_culled: u32,
    pub quality_level: u8,
    pub cache_hit_ratio: f64,
    pub tick_budget: u32,
    pub frame_budget_ms: f32,
    pub frame_carry_ms: f32,
    pub tick_carry: u32,
    pub pool_reuse_ratio: f64,
    pub budget_utilization: f32,
    pub sections_visible: u32,
    pub sections_total: u32,
    pub far_ticked: u64,
    pub ao_passes: u32,
    pub fps_hist: Vec<f32>,
    pub cull_ms_avg: f64,
    pub cull_ms_max: f64,
}

impl DebugSnapshot {
    pub fn culled_percent(&self) -> f32 {
        if self.chunks_total == 0 {
            0.0
        } else {
            (1.0 - self.chunks_visible as f32 / self.chunks_total as f32) * 100.0
        }
    }

    pub fn entities_culled_percent(&self) -> f32 {
        if self.entities_total == 0 {
            0.0
        } else {
            (1.0 - self.entities_visible as f32 / self.entities_total as f32) * 100.0
        }
    }
}

#[derive(Debug, Clone)]
pub struct DebugOverlay {
    pub enabled: bool,
    pub show_header: bool,
}

impl Default for DebugOverlay {
    fn default() -> Self {
        DebugOverlay {
            enabled: true,
            show_header: true,
        }
    }
}

/// Color for a percentage: green when low (good), red when high (bad).
fn pct_color(pct: f32) -> &'static str {
    if pct < 30.0 {
        "a" // green
    } else if pct < 60.0 {
        "e" // yellow
    } else {
        "c" // red
    }
}

/// Color for FPS relative to a 60 fps reference.
fn fps_color(fps: f32) -> &'static str {
    if fps >= 55.0 {
        "a"
    } else if fps >= 30.0 {
        "e"
    } else {
        "c"
    }
}

/// Render an FPS history as a unicode sparkline (▁▂▃▄▅▆▇█).
pub fn sparkline(values: &[f32]) -> String {
    const BLOCKS: [char; 8] = ['▁', '▂', '▃', '▄', '▅', '▆', '▇', '█'];
    if values.is_empty() {
        return String::new();
    }
    let min = values.iter().copied().fold(f32::INFINITY, f32::min);
    let max = values.iter().copied().fold(f32::NEG_INFINITY, f32::max);
    let span = (max - min).max(f32::EPSILON);
    values
        .iter()
        .map(|&v| {
            let t = ((v - min) / span).clamp(0.0, 1.0);
            BLOCKS[(t * 7.999) as usize]
        })
        .collect()
}

impl DebugOverlay {
    pub fn new(enabled: bool) -> Self {
        DebugOverlay {
            enabled,
            show_header: true,
        }
    }

    /// Render the RustPerf section lines for the F3 screen.
    pub fn render(&self, s: &DebugSnapshot) -> Vec<DebugLine> {
        if !self.enabled {
            return Vec::new();
        }
        let mut lines = Vec::new();
        if self.show_header {
            lines.push(DebugLine::colored(
                "b",
                format!(
                    "— RustPerf v{} (pure Rust core) —",
                    env!("CARGO_PKG_VERSION")
                ),
            ));
        }
        lines.push(DebugLine::colored(
            fps_color(s.fps),
            format!(
                "FPS: {:.0}  |  1% low: {:.0}  |  p99: {:.1} ms",
                s.fps, s.one_percent_low, s.p99_ms
            ),
        ));
        lines.push(DebugLine::plain(format!(
            "Cull: {:.2} ms avg (max {:.2} ms) over last {}",
            s.cull_ms_avg,
            s.cull_ms_max,
            s.fps_hist.len().max(1)
        )));
        if !s.fps_hist.is_empty() {
            lines.push(DebugLine::colored(
                fps_color(s.fps),
                format!("FPS trend: {}", sparkline(&s.fps_hist)),
            ));
        }
        lines.push(DebugLine::colored(
            pct_color(s.culled_percent()),
            format!(
                "Chunks: {}/{} visible ({:.0}% culled)",
                s.chunks_visible,
                s.chunks_total,
                s.culled_percent()
            ),
        ));
        lines.push(DebugLine::colored(
            pct_color(s.entities_culled_percent()),
            format!(
                "Entities: {}/{} visible ({:.0}% culled, {} behind walls)",
                s.entities_visible,
                s.entities_total,
                s.entities_culled_percent(),
                s.entities_occlusion_culled
            ),
        ));
        lines.push(DebugLine::colored(
            "d",
            format!(
                "Quality: {}  |  AO passes: {}  |  Mesh cache hit: {:.0}%",
                ["Low", "Medium", "High"][(s.quality_level.saturating_sub(1)) as usize % 3],
                s.ao_passes,
                s.cache_hit_ratio * 100.0
            ),
        ));
        lines.push(DebugLine::colored(
            "d",
            format!(
                "Tick budget: {}/tick (+{} carry)  |  Frame: {:.0} ms (+{:.1})",
                s.tick_budget, s.frame_budget_ms, s.frame_carry_ms, s.tick_carry
            ),
        ));
        lines.push(DebugLine::plain(format!(
            "Mesh cache hit: {:.0}%  |  Vertex pool reuse: {:.0}%  |  Frame budget used: {:.0}%",
            s.cache_hit_ratio * 100.0,
            s.pool_reuse_ratio * 100.0,
            s.budget_utilization * 100.0
        )));
        let sec_pct = if s.sections_total > 0 {
            s.sections_visible as f64 / s.sections_total as f64 * 100.0
        } else {
            0.0
        };
        lines.push(DebugLine::colored(
            pct_color(sec_pct as f32),
            format!(
                "Sections visible: {}/{} ({:.0}%)",
                s.sections_visible, s.sections_total, sec_pct
            ),
        ));
        lines.push(DebugLine::plain(format!(
            "Far-entity ticks (periodic): {}",
            s.far_ticked
        )));
        lines
    }

    pub fn render_plain(&self, s: &DebugSnapshot) -> Vec<String> {
        self.render(s).into_iter().map(|l| l.text).collect()
    }

    /// One-line summary for the right column of the F3 screen.
    pub fn render_right(&self, s: &DebugSnapshot) -> Vec<DebugLine> {
        if !self.enabled {
            return Vec::new();
        }
        vec![DebugLine::colored(
            "b",
            format!(
                "RustPerf v{}: L{}/3, {:.0}% culled, 1% low {:.0} / p95 {:.0} fps",
                env!("CARGO_PKG_VERSION"),
                s.quality_level,
                s.culled_percent(),
                s.one_percent_low,
                if s.p95_ms > 0.0 {
                    1000.0 / s.p95_ms
                } else {
                    0.0
                }
            ),
        )]
    }
}

#[cfg(test)]
mod sparkline_tests {
    use super::sparkline;

    #[test]
    fn sparkline_empty_and_monotonic() {
        assert_eq!(sparkline(&[]), "");
        let s = sparkline(&[10.0, 20.0, 30.0, 60.0]);
        assert_eq!(s.chars().count(), 4);
        assert!(s.starts_with('▁'));
        assert!(s.ends_with('█'));
        // flat input -> all mid blocks
        let flat = sparkline(&[42.0, 42.0]);
        assert!(flat.chars().all(|c| c == '▁'));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample() -> DebugSnapshot {
        DebugSnapshot {
            fps: 60.0,
            one_percent_low: 45.0,
            p99_ms: 22.0,
            p95_ms: 18.0,
            chunks_total: 100,
            chunks_visible: 40,
            entities_total: 50,
            entities_visible: 30,
            entities_occlusion_culled: 0,
            quality_level: 2,
            cache_hit_ratio: 0.87,
            ao_passes: 2,
            fps_hist: vec![],
            cull_ms_avg: 0.0,
            cull_ms_max: 0.0,
            tick_budget: 128,
            frame_budget_ms: 8.0,
            frame_carry_ms: 3.0,
            tick_carry: 0,
            pool_reuse_ratio: 0.75,
            budget_utilization: 0.6,
            sections_visible: 100,
            sections_total: 240,
            far_ticked: 1234,
        }
    }

    #[test]
    fn renders_header_and_lines() {
        let o = DebugOverlay::new(true);
        let lines = o.render(&sample());
        assert_eq!(lines.len(), 10);
        assert!(lines[0].text.contains("RustPerf"));
        assert!(lines[0]
            .text
            .contains(&format!("v{}", env!("CARGO_PKG_VERSION"))));
        assert!(lines[1].text.contains("FPS: 60"));
        assert!(lines[1].text.contains("1% low: 45"));
        assert!(lines[2].text.contains("Cull:"));
        assert!(lines[3].text.contains("60% culled"));
        assert!(lines[4].text.contains("40% culled"));
        assert!(lines[5].text.contains("Quality: Medium"));
        assert!(lines[5].text.contains("87%"));
    }

    #[test]
    fn disabled_renders_nothing() {
        let o = DebugOverlay::new(false);
        assert!(o.render(&sample()).is_empty());
    }

    #[test]
    fn colors_follow_thresholds() {
        assert_eq!(fps_color(60.0), "a");
        assert_eq!(fps_color(40.0), "e");
        assert_eq!(fps_color(10.0), "c");
        assert_eq!(pct_color(10.0), "a");
        assert_eq!(pct_color(45.0), "e");
        assert_eq!(pct_color(80.0), "c");
    }

    #[test]
    fn right_line_is_single_summary() {
        let o = DebugOverlay::new(true);
        let lines = o.render_right(&sample());
        assert_eq!(lines.len(), 1);
        assert!(lines[0].text.contains("RustPerf v"));
        assert!(lines[0].text.contains("L2/3"));
        assert!(lines[0].text.contains("60% culled"));
        assert!(DebugOverlay::new(false).render_right(&sample()).is_empty());
    }

    #[test]
    fn zero_totals_do_not_divide_by_zero() {
        let s = DebugSnapshot::default();
        assert_eq!(s.culled_percent(), 0.0);
        assert_eq!(s.entities_culled_percent(), 0.0);
        let o = DebugOverlay::new(true);
        let lines = o.render_plain(&s);
        assert!(lines.iter().any(|l| l.contains("0% culled")));
    }
}
