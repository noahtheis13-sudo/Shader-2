pub const WINDOW: usize = 120;

#[derive(Debug, Clone)]
pub struct RollingStats {
    samples: [f64; WINDOW],
    index: usize,
    count: usize,
    sum: f64,
}

impl Default for RollingStats {
    fn default() -> Self {
        Self::new()
    }
}

impl RollingStats {
    pub fn new() -> Self {
        RollingStats {
            samples: [0.0; WINDOW],
            index: 0,
            count: 0,
            sum: 0.0,
        }
    }

    pub fn record(&mut self, v: f64) {
        if self.count == WINDOW {
            // window full: subtract the evicted sample
            self.sum -= self.samples[self.index];
        }
        self.samples[self.index] = v;
        self.sum += v;
        self.index = (self.index + 1) % WINDOW;
        self.count = (self.count + 1).min(WINDOW);
    }

    pub fn count(&self) -> usize {
        self.count
    }

    /// O(1) average via running sum.
    pub fn avg(&self) -> f64 {
        if self.count == 0 {
            return 0.0;
        }
        self.sum / self.count as f64
    }

    pub fn max(&self) -> f64 {
        self.samples[..self.count]
            .iter()
            .copied()
            .fold(f64::NEG_INFINITY, f64::max)
    }

    pub fn min(&self) -> f64 {
        self.samples[..self.count]
            .iter()
            .copied()
            .fold(f64::INFINITY, f64::min)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rolling_window_overwrites_oldest() {
        let mut s = RollingStats::new();
        for i in 0..WINDOW + 10 {
            s.record(i as f64);
        }
        assert_eq!(s.count(), WINDOW);
        assert_eq!(s.min(), 10.0);
        assert_eq!(s.max(), (WINDOW + 9) as f64);
    }

    #[test]
    fn avg_stays_correct_after_window_eviction() {
        let mut s = RollingStats::new();
        for i in 0..WINDOW + 10 {
            s.record(i as f64);
        }
        // window holds 10..WINDOW+9; avg must be exact, not accumulate error
        let expected = (10..WINDOW + 10).map(|i| i as f64).sum::<f64>() / WINDOW as f64;
        assert!(
            (s.avg() - expected).abs() < 1e-9,
            "{} vs {}",
            s.avg(),
            expected
        );
    }

    #[test]
    fn avg_of_empty_is_zero() {
        assert_eq!(RollingStats::new().avg(), 0.0);
    }
}

#[derive(Debug, Clone, Default)]
pub struct FpsCounter {
    window_start_ms: Option<u64>,
    frames: u32,
    fps: f32,
}

impl FpsCounter {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn record_frame(&mut self, now_ms: u64) {
        if self.window_start_ms.is_none() {
            self.window_start_ms = Some(now_ms);
            self.frames = 0;
        }
        self.frames += 1;
        let elapsed = now_ms.saturating_sub(self.window_start_ms.unwrap_or(now_ms));
        if elapsed >= 1000 {
            self.fps = self.frames as f32 * 1000.0 / elapsed as f32;
            self.window_start_ms = Some(now_ms);
            self.frames = 0;
        }
    }

    pub fn fps(&self) -> f32 {
        self.fps
    }
}

#[cfg(test)]
mod fps_tests {
    use super::*;

    #[test]
    fn computes_fps_over_one_second() {
        let mut c = FpsCounter::new();
        for i in 0..60u64 {
            c.record_frame(i * 16);
        }
        c.record_frame(1000);
        assert!(
            (c.fps() - 60.0).abs() < 2.0,
            "expected ~60 fps, got {}",
            c.fps()
        );
    }
}

/// Number of frame times kept for percentile computation.
pub const FRAME_WINDOW: usize = 240;

/// Frame-time statistics with percentiles — this is what actually measures
/// 1% lows: the average FPS hides spikes, the worst 1% of frame times do not.
#[derive(Debug, Clone)]
pub struct FrameTimeStats {
    samples: [f32; FRAME_WINDOW],
    index: usize,
    count: usize,
}

impl Default for FrameTimeStats {
    fn default() -> Self {
        Self::new()
    }
}

impl FrameTimeStats {
    pub fn new() -> Self {
        FrameTimeStats {
            samples: [0.0; FRAME_WINDOW],
            index: 0,
            count: 0,
        }
    }

    /// Record one frame's duration in milliseconds.
    pub fn record_frame_ms(&mut self, ms: f32) {
        self.samples[self.index] = ms.max(0.0);
        self.index = (self.index + 1) % FRAME_WINDOW;
        self.count = (self.count + 1).min(FRAME_WINDOW);
    }

    pub fn count(&self) -> usize {
        self.count
    }

    /// Average FPS over the window.
    pub fn avg_fps(&self) -> f32 {
        if self.count == 0 {
            return 0.0;
        }
        let avg_ms = self.samples[..self.count].iter().sum::<f32>() / self.count as f32;
        if avg_ms <= 0.0 {
            return 0.0;
        }
        1000.0 / avg_ms
    }

    /// p-th percentile frame time in ms (p in 0..=100). p99 = the frame
    /// time that 99% of frames beat.
    pub fn percentile_ms(&self, p: f32) -> f32 {
        if self.count == 0 {
            return 0.0;
        }
        let mut sorted: Vec<f32> = self.samples[..self.count].to_vec();
        sorted.sort_by(|a, b| a.partial_cmp(b).unwrap_or(std::cmp::Ordering::Equal));
        let p = p.clamp(0.0, 100.0);
        let rank = ((p / 100.0) * (sorted.len() - 1) as f32).ceil() as usize;
        sorted[rank.min(sorted.len() - 1)]
    }

    pub fn p99_ms(&self) -> f32 {
        self.percentile_ms(99.0)
    }

    pub fn p95_ms(&self) -> f32 {
        self.percentile_ms(95.0)
    }

    /// 1% low FPS: average of the worst 1% of frame times, expressed as FPS.
    pub fn one_percent_low_fps(&self) -> f32 {
        if self.count == 0 {
            return 0.0;
        }
        let mut sorted: Vec<f32> = self.samples[..self.count].to_vec();
        sorted.sort_by(|a, b| a.partial_cmp(b).unwrap_or(std::cmp::Ordering::Equal));
        let n_worst = (sorted.len() / 100).max(1);
        let worst = &sorted[sorted.len() - n_worst..];
        let avg_worst_ms = worst.iter().sum::<f32>() / worst.len() as f32;
        if avg_worst_ms <= 0.0 {
            return 0.0;
        }
        1000.0 / avg_worst_ms
    }
}

#[cfg(test)]
mod frame_time_tests {
    use super::*;

    #[test]
    fn one_percent_low_reflects_spikes() {
        let mut s = FrameTimeStats::new();
        // 99 frames at 16ms (60 fps) + 1 spike of 100ms in 100 frames
        for _ in 0..99 {
            s.record_frame_ms(16.0);
        }
        s.record_frame_ms(100.0);
        assert!(
            (s.avg_fps() - 61.0).abs() < 3.0,
            "avg fps ~61, got {}",
            s.avg_fps()
        );
        // worst 1% = the 100ms spike -> 10 fps 1% low
        assert!(
            (s.one_percent_low_fps() - 10.0).abs() < 0.5,
            "1% low ~10 fps, got {}",
            s.one_percent_low_fps()
        );
        assert!(s.p99_ms() >= 100.0 - 0.001 || s.p99_ms() > 16.0);
    }

    #[test]
    fn percentiles_of_empty_are_zero() {
        let s = FrameTimeStats::new();
        assert_eq!(s.avg_fps(), 0.0);
        assert_eq!(s.p99_ms(), 0.0);
        assert_eq!(s.one_percent_low_fps(), 0.0);
    }

    #[test]
    fn window_is_bounded() {
        let mut s = FrameTimeStats::new();
        for i in 0..FRAME_WINDOW + 50 {
            s.record_frame_ms(i as f32);
        }
        assert_eq!(s.count(), FRAME_WINDOW);
    }

    #[test]
    fn p95_between_p50_and_p99() {
        let mut s = FrameTimeStats::new();
        for i in 1..=100 {
            s.record_frame_ms(i as f32);
        }
        assert!(s.percentile_ms(50.0) <= s.p95_ms());
        assert!(s.p95_ms() <= s.p99_ms());
    }

    #[test]
    fn percentile_monotonic() {
        let mut s = FrameTimeStats::new();
        for i in 1..=100 {
            s.record_frame_ms(i as f32);
        }
        assert!(s.percentile_ms(50.0) <= s.percentile_ms(90.0));
        assert!(s.percentile_ms(90.0) <= s.percentile_ms(99.0));
        assert!(s.percentile_ms(99.0) <= s.percentile_ms(100.0));
    }
}
