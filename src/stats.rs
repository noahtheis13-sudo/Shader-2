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
