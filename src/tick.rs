//! Block-entity tick scheduler (inspired by SparklyPaper / Carpet-style
//! throttling): only a bounded number of block entities tick per game tick,
//! nearest first, and entities beyond `far_distance` are throttled to tick
//! only every `far_period`-th tick.

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct TickCandidate {
    pub id: u32,
    pub dist_sq: f64,
}

#[derive(Debug, Clone)]
pub struct TickScheduler {
    pub budget_per_tick: u32,
    pub far_distance: f64,
    pub far_period: u32,
    tick_counter: u64,
    carry: u32,
    far_ticked: u64,
}

impl TickScheduler {
    pub fn new(budget_per_tick: u32, far_distance: f64, far_period: u32) -> Self {
        TickScheduler {
            budget_per_tick: budget_per_tick.max(1),
            far_distance: far_distance.max(1.0),
            far_period: far_period.clamp(2, 64),
            tick_counter: 0,
            carry: 0,
            far_ticked: 0,
        }
    }

    /// Advance one game tick; returns the tick counter value for this tick.
    pub fn advance(&mut self) -> u64 {
        let t = self.tick_counter;
        self.tick_counter = self.tick_counter.wrapping_add(1);
        t
    }

    pub fn tick_counter(&self) -> u64 {
        self.tick_counter
    }

    /// Whether a far-away entity should tick on the given tick counter.
    /// Deterministic: depends only on (id, tick) so no state is needed.
    pub fn far_entity_ticks(&self, id: u32, tick: u64) -> bool {
        // Spread ids across the period so not all far entities align.
        let phase = (id % self.far_period) as u64;
        tick % self.far_period as u64 == phase
    }

    /// Select which candidates tick this round: nearest first, up to the
    /// budget; far candidates only when their throttle phase hits and only
    /// after all near candidates were considered.
    pub fn select_batch(&mut self, candidates: &[TickCandidate]) -> Vec<u32> {
        let tick = self.advance();
        let far_sq = self.far_distance * self.far_distance;
        let mut near: Vec<&TickCandidate> = Vec::new();
        let mut far: Vec<&TickCandidate> = Vec::new();
        for c in candidates {
            if c.dist_sq <= far_sq {
                near.push(c);
            } else {
                far.push(c);
            }
        }
        near.sort_by(|a, b| {
            a.dist_sq
                .partial_cmp(&b.dist_sq)
                .unwrap_or(std::cmp::Ordering::Equal)
        });
        far.sort_by(|a, b| {
            a.dist_sq
                .partial_cmp(&b.dist_sq)
                .unwrap_or(std::cmp::Ordering::Equal)
        });

        // effective budget = base + carried slack (capped at 2x base)
        let budget = self.budget_per_tick + self.carry.min(self.budget_per_tick);
        let mut out = Vec::new();
        for c in near.iter().take(budget as usize) {
            out.push(c.id);
        }
        let remaining = (budget as usize).saturating_sub(out.len());
        let far_ids: Vec<u32> = far
            .iter()
            .filter(|c| self.far_entity_ticks(c.id, tick))
            .take(remaining)
            .map(|c| c.id)
            .collect();
        self.far_ticked += far_ids.len() as u64;
        out.extend(far_ids);
        // unused budget carries over, capped at one base budget
        self.carry = (budget - out.len() as u32).min(self.budget_per_tick);
        out
    }

    pub fn carried(&self) -> u32 {
        self.carry
    }

    /// Total far-entity ticks executed so far (stat for the F3 overlay).
    pub fn far_ticked(&self) -> u64 {
        self.far_ticked
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cand(id: u32, d: f64) -> TickCandidate {
        TickCandidate { id, dist_sq: d * d }
    }

    #[test]
    fn budget_limits_batch() {
        let mut s = TickScheduler::new(2, 64.0, 8);
        let batch = s.select_batch(&[cand(1, 1.0), cand(2, 2.0), cand(3, 3.0)]);
        assert_eq!(batch.len(), 2);
        assert_eq!(batch, vec![1, 2], "nearest first");
    }

    #[test]
    fn far_entities_throttled_by_phase() {
        let mut s = TickScheduler::new(64, 10.0, 4);
        // all far: only ids whose phase matches the tick tick
        let cands: Vec<TickCandidate> = (0..8).map(|i| cand(i, 100.0)).collect();
        let mut total = 0;
        for _ in 0..4 {
            total += s.select_batch(&cands).len();
        }
        // over one full period of 4 ticks, each id ticks exactly once
        assert_eq!(total, 8);
    }

    #[test]
    fn far_entities_never_when_budget_exhausted_by_near() {
        let mut s = TickScheduler::new(1, 10.0, 2);
        let batch = s.select_batch(&[cand(1, 1.0), cand(2, 500.0)]);
        assert_eq!(batch, vec![1]);
    }

    #[test]
    fn deterministic_across_runs() {
        let cands: Vec<TickCandidate> = (0..16).map(|i| cand(i, 50.0 + i as f64)).collect();
        let mut a = TickScheduler::new(8, 10.0, 4);
        let mut b = TickScheduler::new(8, 10.0, 4);
        for _ in 0..10 {
            assert_eq!(a.select_batch(&cands), b.select_batch(&cands));
        }
    }

    #[test]
    fn unused_budget_carries_over_capped() {
        let mut s = TickScheduler::new(4, 64.0, 8);
        // only 1 near candidate -> 3 unused, carried (capped at 4)
        let batch = s.select_batch(&[cand(1, 1.0)]);
        assert_eq!(batch, vec![1]);
        assert_eq!(s.carried(), 3);
        // next tick: budget 4+3=7, still only 1 candidate -> carry = min(7-1, 4) = 4
        s.select_batch(&[cand(1, 1.0)]);
        assert_eq!(s.carried(), 4);
    }

    #[test]
    fn clamps_invalid_params() {
        let s = TickScheduler::new(0, -5.0, 1);
        assert_eq!(s.budget_per_tick, 1);
        assert_eq!(s.far_period, 2);
        assert!(s.far_distance >= 1.0);
    }
}

#[cfg(test)]
mod quickcheck_tests {
    use quickcheck::quickcheck;

    quickcheck! {
        fn select_batch_respects_budget(budget: u32, n: u16, seed: u64) -> bool {
            let mut s = super::TickScheduler::new(budget.max(1), 64.0, 8);
            let mut st = seed.max(1);
            let cands: Vec<super::TickCandidate> = (0..n.min(200))
                .map(|i| {
                    st = st.wrapping_mul(1103515245).wrapping_add(12345);
                    super::TickCandidate { id: i as u32, dist_sq: (st % 10000) as f64 }
                })
                .collect();
            let budget = budget.max(1);
            let batch = s.select_batch(&cands);
            (batch.len() as u32) <= budget + s.carried()
        }
    }
}
