pub const WINDOW: usize = 120;

#[derive(Debug, Clone)]
pub struct RollingStats {
    samples: [f64; WINDOW],
    index: usize,
    count: usize,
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
        }
    }

    pub fn record(&mut self, v: f64) {
        self.samples[self.index] = v;
        self.index = (self.index + 1) % WINDOW;
        self.count = (self.count + 1).min(WINDOW);
    }

    pub fn count(&self) -> usize {
        self.count
    }

    pub fn avg(&self) -> f64 {
        if self.count == 0 {
            return 0.0;
        }
        self.samples[..self.count].iter().sum::<f64>() / self.count as f64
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
