//! Adaptive quality scaling (inspired by Dynamic FPS / Adaptive Performance):
//! monitors the FPS counter and steps a quality level up/down with hysteresis
//! so the level does not oscillate. Higher level = more aggressive culling
//! and smaller tick budgets.

use crate::stats::{FpsCounter, FrameTimeStats};

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct QualitySettings {
    pub level: u8,
    pub cull_radius: u32,
    pub entity_render_distance: f64,
    pub tick_budget: u32,
}

pub const LEVEL_COUNT: u8 = 4;

/// Level 0 = highest quality (vanilla-like), level 3 = max performance.
fn settings_for_level(level: u8) -> QualitySettings {
    let level = level.min(LEVEL_COUNT - 1);
    match level {
        0 => QualitySettings {
            level,
            cull_radius: 1,
            entity_render_distance: 64.0,
            tick_budget: 256,
        },
        1 => QualitySettings {
            level,
            cull_radius: 2,
            entity_render_distance: 48.0,
            tick_budget: 128,
        },
        2 => QualitySettings {
            level,
            cull_radius: 2,
            entity_render_distance: 32.0,
            tick_budget: 64,
        },
        _ => QualitySettings {
            level: 3,
            cull_radius: 3,
            entity_render_distance: 24.0,
            tick_budget: 32,
        },
    }
}

#[derive(Debug, Clone)]
pub struct AdaptiveQuality {
    pub target_fps: f32,
    /// FPS must stay below `low` for `down_streak_limit` consecutive seconds
    /// before stepping down (stepping down = higher level = more performance).
    pub low_fps: f32,
    pub high_fps: f32,
    level: u8,
    down_streak: u32,
    up_streak: u32,
    streak_limit: u32,
    enabled: bool,
    frame_times: FrameTimeStats,
    dwell: u32,
    min_dwell: u32,
}

impl AdaptiveQuality {
    pub fn new(target_fps: f32, enabled: bool) -> Self {
        AdaptiveQuality {
            target_fps: target_fps.clamp(20.0, 240.0),
            low_fps: (target_fps * 0.85).max(10.0),
            high_fps: (target_fps * 1.10).max(15.0),
            level: 1,
            down_streak: 0,
            up_streak: 0,
            streak_limit: 3,
            enabled,
            frame_times: FrameTimeStats::new(),
            dwell: 0,
            min_dwell: 2,
        }
    }

    pub fn level(&self) -> u8 {
        self.level
    }

    pub fn settings(&self) -> QualitySettings {
        settings_for_level(self.level)
    }

    /// Feed one FPS sample (one per second is typical). Returns the new level
    /// if it changed.
    pub fn update(&mut self, fps: f32) -> Option<u8> {
        if !self.enabled || fps <= 0.0 {
            return None;
        }
        self.dwell = self.dwell.saturating_add(1);
        let dwell_ok = self.dwell >= self.min_dwell;
        if fps < self.low_fps && self.level < LEVEL_COUNT - 1 {
            self.down_streak += 1;
            self.up_streak = 0;
            if self.down_streak >= self.streak_limit && dwell_ok {
                self.down_streak = 0;
                self.dwell = 0;
                self.level += 1;
                return Some(self.level);
            }
        } else if fps > self.high_fps && self.level > 0 {
            self.up_streak += 1;
            self.down_streak = 0;
            if self.up_streak >= self.streak_limit && dwell_ok {
                self.up_streak = 0;
                self.dwell = 0;
                self.level -= 1;
                return Some(self.level);
            }
        } else {
            self.down_streak = 0;
            self.up_streak = 0;
        }
        None
    }

    /// Convenience: pull the current fps from a counter and update.
    pub fn update_from_counter(&mut self, counter: &FpsCounter) -> Option<u8> {
        let fps = counter.fps();
        self.update(fps)
    }

    /// Current FPS from the recorded frame-time window (0 if no samples).
    pub fn current_fps(&self) -> f32 {
        self.frame_times.avg_fps()
    }

    /// Record a frame time sample (ms) into the stats window.
    pub fn record_frame(&mut self, ms: f32) {
        self.frame_times.record_frame_ms(ms);
    }

    /// Frame-time-based update: the real lever against 1% lows. Records the
    /// frame time and steps the level up when the **1% low FPS** (not the
    /// average) falls below the low threshold — spikes drag the level down
    /// even when the average FPS looks fine.
    pub fn update_frame_time(&mut self, frame_ms: f32) -> Option<u8> {
        self.frame_times.record_frame_ms(frame_ms);
        if !self.enabled || self.frame_times.count() < 30 {
            return None;
        }
        let low_fps = self.frame_times.one_percent_low_fps();
        self.update(low_fps)
    }

    /// Current 1% low FPS over the recent window (0 when not enough data).
    pub fn one_percent_low_fps(&self) -> f32 {
        self.frame_times.one_percent_low_fps()
    }

    /// p99 frame time in ms over the recent window.
    pub fn p99_frame_ms(&self) -> f32 {
        self.frame_times.p99_ms()
    }

    /// p95 frame time in ms over the recent window.
    pub fn p95_frame_ms(&self) -> f32 {
        self.frame_times.p95_ms()
    }

    /// Human-readable level name for the GUI/F3.
    pub fn level_name(&self) -> &'static str {
        match self.level {
            1 => "High",
            2 => "Medium",
            _ => "Low",
        }
    }

    /// Cull radius scaled by quality level: L1 (best) = full radius,
    /// L3 (lowest) = radius - 1 (more aggressive culling under load).
    pub fn cull_radius_for_level(&self, base: u32) -> u32 {
        base.saturating_sub((self.level as u32).saturating_sub(1))
            .max(1)
    }

    /// Entity LOD thinning factor for the current level: L1 = every 2nd far
    /// entity, L2 = every 3rd, L3 = every 4th.
    pub fn lod_thin_factor(&self) -> u32 {
        match self.level {
            1 => 2,
            2 => 3,
            _ => 4,
        }
    }

    /// Force the quality level (clamped to 1..=3). Used by tests and by
    /// config reloads; normal operation derives it from frame times.
    pub fn set_level(&mut self, level: u8) {
        self.level = level.clamp(1, 3);
    }

    /// Smooth-lighting passes scaled by quality level: L1 (best) = 2 passes,
    /// L2 = 1 pass, L3 (lowest) = 0 passes (raw AO only, cheaper under load).
    pub fn ao_passes_for_level(&self) -> u32 {
        match self.level {
            1 => 2,
            2 => 1,
            _ => 0,
        }
    }

    /// Entity render distance scaled by quality level: L3 = 75% of base.
    pub fn entity_distance_for_level(&self, base: f64) -> f64 {
        match self.level {
            1 => base,
            2 => base * 0.875,
            _ => base * 0.75,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn steps_down_after_sustained_low_fps() {
        let mut q = AdaptiveQuality::new(60.0, true);
        assert_eq!(q.level(), 1);
        assert_eq!(q.update(30.0), None);
        assert_eq!(q.update(30.0), None);
        assert_eq!(q.update(30.0), Some(2), "3 low samples -> level 2");
        assert_eq!(q.level(), 2);
    }

    #[test]
    fn steps_up_after_sustained_high_fps() {
        let mut q = AdaptiveQuality::new(60.0, true);
        q.level = 2;
        for _ in 0..3 {
            q.update(90.0);
        }
        assert_eq!(q.level(), 1);
    }

    #[test]
    fn min_dwell_delays_level_change() {
        let mut q = AdaptiveQuality::new(60.0, true);
        assert_eq!(q.update(30.0), None); // streak 1, dwell 1 < min_dwell 2
        assert_eq!(q.update(30.0), None); // streak 2, dwell 2 but streak < 3
        assert_eq!(q.update(30.0), Some(2)); // streak 3 + dwell 3: change fires
    }

    #[test]
    fn level_names() {
        let mut q = AdaptiveQuality::new(60.0, true);
        assert_eq!(q.level_name(), "High");
        q.level = 2;
        assert_eq!(q.level_name(), "Medium");
        q.level = 3;
        assert_eq!(q.level_name(), "Low");
    }

    #[test]
    fn ao_passes_scale_with_level() {
        let mut q = AdaptiveQuality::new(60.0, true);
        assert_eq!(q.level(), 1);
        assert_eq!(q.ao_passes_for_level(), 2);
        q.level = 2;
        assert_eq!(q.ao_passes_for_level(), 1);
        q.level = 3;
        assert_eq!(q.ao_passes_for_level(), 0);
    }

    #[test]
    fn level_scales_cull_radius_and_entity_distance() {
        let mut q = AdaptiveQuality::new(60.0, true);
        assert_eq!(q.cull_radius_for_level(3), 3); // L1
        assert_eq!(q.entity_distance_for_level(64.0), 64.0);
        q.level = 3;
        assert_eq!(q.cull_radius_for_level(3), 1); // most aggressive
        assert_eq!(q.entity_distance_for_level(64.0), 48.0);
        q.level = 2;
        assert_eq!(q.cull_radius_for_level(3), 2);
        assert!((q.entity_distance_for_level(64.0) - 56.0).abs() < 1e-9);
    }

    #[test]
    fn hysteresis_prevents_oscillation() {
        let mut q = AdaptiveQuality::new(60.0, true);
        // fps in the dead zone between low(51) and high(66): no change
        for _ in 0..10 {
            assert_eq!(q.update(58.0), None);
        }
        assert_eq!(q.level(), 1);
    }

    #[test]
    fn disabled_never_changes() {
        let mut q = AdaptiveQuality::new(60.0, false);
        for _ in 0..10 {
            assert_eq!(q.update(1.0), None);
        }
        assert_eq!(q.level(), 1);
    }

    #[test]
    fn level_never_exceeds_bounds() {
        let mut q = AdaptiveQuality::new(60.0, true);
        for _ in 0..20 {
            q.update(5.0);
        }
        assert_eq!(q.level(), LEVEL_COUNT - 1);
        for _ in 0..20 {
            q.update(240.0);
        }
        assert_eq!(q.level(), 0);
    }

    #[test]
    fn settings_are_monotonic_in_performance() {
        let s0 = settings_for_level(0);
        let s3 = settings_for_level(3);
        assert!(s3.tick_budget < s0.tick_budget);
        assert!(s3.entity_render_distance < s0.entity_render_distance);
        assert!(s3.cull_radius >= s0.cull_radius);
    }

    #[test]
    fn reacts_to_one_percent_lows_not_average() {
        let mut q = AdaptiveQuality::new(60.0, true);
        // 40 frames at 16ms + spikes of 80ms sprinkled in -> avg fps still
        // decent (~50), but 1% low is ~12 fps -> must step down
        for i in 0..120 {
            let ms = if i % 10 == 0 { 80.0 } else { 16.0 };
            q.update_frame_time(ms);
        }
        assert!(
            q.level() > 1,
            "expected level > 1 due to 1% lows, got {} (1% low = {:.1})",
            q.level(),
            q.one_percent_low_fps()
        );
    }

    #[test]
    fn stable_frames_keep_level() {
        let mut q = AdaptiveQuality::new(60.0, true);
        for _ in 0..120 {
            q.update_frame_time(16.0);
        }
        assert_eq!(q.level(), 1, "stable 60fps must not change level");
        assert!(q.one_percent_low_fps() > 55.0);
        assert!(q.p99_frame_ms() <= 16.0 + 0.001);
    }

    #[test]
    fn works_with_fps_counter() {
        let mut counter = FpsCounter::new();
        let mut q = AdaptiveQuality::new(60.0, true);
        // simulate ~30 fps, one update per second for 5 seconds
        for sec in 0..5u64 {
            for f in 0..30u64 {
                counter.record_frame(sec * 1000 + f * 33);
            }
            q.update_from_counter(&counter);
        }
        assert!(
            q.level() > 1,
            "expected level > 1 after sustained 30 fps, got {}",
            q.level()
        );
    }
}
