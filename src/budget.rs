//! Frame-budget work spreading (the main lever against 1% lows):
//! instead of doing all pending chunk work in one frame — which produces a
//! visible hitch — only the work that fits into the per-frame time budget is
//! executed and the rest is carried over to the next frame. Unused budget
//! carries over up to a cap so bursts are smoothed, not amplified.

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct WorkItem {
    pub id: u32,
    /// Estimated cost in milliseconds.
    pub cost_ms: f32,
}

#[derive(Debug, Clone)]
pub struct FrameBudget {
    pub budget_ms: f32,
    /// Carried-over unused budget from previous frames (capped).
    carry_ms: f32,
    /// How much budget was spent in the last select() call.
    spent_ms: f32,
    /// Cap for the carry-over, as a multiple of budget_ms.
    pub max_carry_ratio: f32,
}

impl FrameBudget {
    pub fn new(budget_ms: f32) -> Self {
        FrameBudget {
            budget_ms: budget_ms.clamp(0.5, 33.0),
            carry_ms: 0.0,
            spent_ms: 0.0,
            max_carry_ratio: 2.0,
        }
    }

    /// Effective budget for this frame = budget + carried-over slack.
    pub fn effective_budget_ms(&self) -> f32 {
        self.budget_ms + self.carry_ms
    }

    /// Fraction of this frame's available budget (spent + carried) that was
    /// actually spent in the last select() — 0.5 means half used, half saved.
    pub fn utilization(&self) -> f32 {
        let total = self.spent_ms + self.carry_ms;
        if total <= 0.0 {
            return 0.0;
        }
        self.spent_ms / total
    }

    pub fn carried_ms(&self) -> f32 {
        self.carry_ms
    }

    /// Select the items that fit into this frame's budget, heaviest-first
    /// among those that fit is NOT used — we keep arrival order so chunk
    /// rebuilds stay fair (near chunks were queued first by the streamer).
    /// Returns (selected ids in order, leftover items).
    pub fn select(&mut self, items: &[WorkItem]) -> (Vec<u32>, Vec<WorkItem>) {
        let mut budget = self.effective_budget_ms();
        let mut selected = Vec::new();
        let mut leftover = Vec::new();
        for item in items {
            if item.cost_ms <= budget {
                budget -= item.cost_ms;
                selected.push(item.id);
            } else {
                leftover.push(*item);
            }
        }
        // Whatever budget remains is carried over, capped.
        let cap = self.budget_ms * self.max_carry_ratio;
        self.spent_ms = self.effective_budget_ms() - budget;
        self.carry_ms = (budget.min(cap)).max(0.0);
        (selected, leftover)
    }

    /// Reset the carry-over (e.g. after a scene change where leftover work
    /// is no longer relevant).
    pub fn reset_carry(&mut self) {
        self.carry_ms = 0.0;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn item(id: u32, cost: f32) -> WorkItem {
        WorkItem { id, cost_ms: cost }
    }

    #[test]
    fn fits_within_budget() {
        let mut b = FrameBudget::new(10.0);
        let (sel, left) = b.select(&[item(1, 4.0), item(2, 5.0), item(3, 6.0)]);
        assert_eq!(sel, vec![1, 2]);
        assert_eq!(left, vec![item(3, 6.0)]);
    }

    #[test]
    fn unused_budget_carries_over_capped() {
        let mut b = FrameBudget::new(10.0);
        // spend only 2ms -> 8ms carry
        let (sel, _) = b.select(&[item(1, 2.0)]);
        assert_eq!(sel, vec![1]);
        assert!((b.carried_ms() - 8.0).abs() < 1e-4);
        // next frame: effective = 10 + 8 = 18
        assert!((b.effective_budget_ms() - 18.0).abs() < 1e-4);
        // carry is capped at 2x budget
        b.select(&[]);
        assert!(b.carried_ms() <= 20.0 + 1e-4);
    }

    #[test]
    fn huge_item_never_fits_and_stays_queued() {
        let mut b = FrameBudget::new(5.0);
        let (sel, left) = b.select(&[item(9, 100.0)]);
        assert!(sel.is_empty());
        assert_eq!(left.len(), 1);
    }

    #[test]
    fn smoothing_spreads_burst_over_frames() {
        // 10 items of 3ms each, budget 5ms/frame -> 1 per frame + carry
        let mut b = FrameBudget::new(5.0);
        let items: Vec<WorkItem> = (0..10).map(|i| item(i, 3.0)).collect();
        let mut remaining: Vec<WorkItem> = items;
        let mut frames = 0;
        let mut done = Vec::new();
        while !remaining.is_empty() && frames < 100 {
            let (sel, left) = b.select(&remaining);
            done.extend(sel);
            remaining = left;
            frames += 1;
        }
        assert_eq!(done.len(), 10);
        assert!(
            frames >= 4,
            "burst must be spread over several frames, took {frames}"
        );
        assert!(frames <= 10);
    }

    #[test]
    fn reset_carry_clears_slack() {
        let mut b = FrameBudget::new(10.0);
        b.select(&[item(1, 1.0)]);
        assert!(b.carried_ms() > 0.0);
        b.reset_carry();
        assert_eq!(b.carried_ms(), 0.0);
    }
}

#[cfg(test)]
mod util_tests {
    use super::*;

    #[test]
    fn utilization_scales_with_usage() {
        let mut b = FrameBudget::new(10.0);
        let (sel, _) = b.select(&[crate::budget::WorkItem {
            id: 1,
            cost_ms: 5.0,
        }]);
        assert_eq!(sel, vec![1]);
        assert!((b.utilization() - 0.5).abs() < 1e-6);
    }
}
