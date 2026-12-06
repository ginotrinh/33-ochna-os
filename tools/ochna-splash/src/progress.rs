// OCHNA-D6: how far the splash's progress bar is filled (SPEC phase 6 round 2 criterion 3).
//! Two sources, the larger wins, and the bar only moves forward:
//! * time: `time_estimate`, a curve from the splash's start that never stops climbing, so the bar still creeps
//!   when systemd reports nothing (the initramfs has no systemd, and a hung boot should not look frozen);
//! * systemd: `Manager.Progress` (the share of queued jobs that are done), read once the real root is mounted,
//!   mapped to the second part of the bar by `systemd_estimate`.
//!
//! The bar stays below `BEFORE_RELEASE_MAX` while it is shown. When the greeter is about to start (`releasing`) and
//! the compositor has no backdrop frame to continue from (it will fade the screen to its own colour), the bar runs
//! to full at `RELEASE_SPEED` first; with a backdrop frame it keeps moving below full until the compositor's first
//! frame replaces it.
//! ponytail: the time curve is a fixed guess (the P50 splash lives about 8 s), not learned from earlier boots;
//! upgrade path: save the splash's lifetime to the root at release and read it back from the initramfs hook.

/// Share of the bar the time curve reaches, with a 5 s time constant: 43 % at 3.5 s (the P50 reaches its real root
/// at about that time), 72 % at 8 s.
pub const TIME_CAP: f32 = 0.85;
pub const TIME_TAU: f64 = 5.0;
/// A second, slow part on top, so a boot of a minute still moves: 0.12 more over a 40 s constant.
pub const CREEP_CAP: f32 = 0.12;
pub const CREEP_TAU: f64 = 40.0;
/// The bar never shows full before the greeter is about to start.
pub const BEFORE_RELEASE_MAX: f32 = 0.97;
/// systemd's Progress 0..1 maps to SYSTEMD_FROM..SYSTEMD_FROM + SYSTEMD_SPAN of the bar.
pub const SYSTEMD_FROM: f32 = 0.35;
pub const SYSTEMD_SPAN: f32 = 0.60;
/// Fastest the bar may move, per second: a jump of the target (systemd answering after a gap) is spread over time.
pub const MAX_SPEED: f32 = 0.8;
/// Speed of the final run to full, per second.
pub const RELEASE_SPEED: f32 = 4.0;

/// The time curve at `t` seconds after the splash started.
pub fn time_estimate(t: f64) -> f32 {
    let t = t.max(0.0);
    TIME_CAP * (1.0 - (-t / TIME_TAU).exp() as f32) + CREEP_CAP * (1.0 - (-t / CREEP_TAU).exp() as f32)
}

/// systemd's `Progress` as a position on the bar.
pub fn systemd_estimate(progress: f32) -> f32 {
    SYSTEMD_FROM + SYSTEMD_SPAN * progress.clamp(0.0, 1.0)
}

/// The bar's state between ticks.
pub struct Bar {
    shown: f32,
    at: f64,
}

impl Bar {
    pub fn new(now: f64) -> Bar {
        Bar { shown: 0.0, at: now }
    }

    /// Move to `now` (monotonic seconds): `since_start` seconds after the splash started, `systemd` the latest
    /// Manager.Progress if known, `releasing` once the greeter is about to start. Returns the fill 0..=1.
    /// One step never covers more than 0.25 s of movement, so a long stall of the caller (a slow card probe) does
    /// not make the bar jump.
    pub fn advance(&mut self, now: f64, since_start: f64, systemd: Option<f32>, releasing: bool) -> f32 {
        let dt = (now - self.at).clamp(0.0, 0.25) as f32;
        self.at = now;
        let (target, speed) = if releasing {
            (1.0, RELEASE_SPEED)
        } else {
            let t = time_estimate(since_start);
            let s = systemd.map_or(0.0, systemd_estimate);
            (t.max(s).min(BEFORE_RELEASE_MAX), MAX_SPEED)
        };
        self.shown = (self.shown + speed * dt).min(target).max(self.shown);
        self.shown
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Run the bar at 30 ticks a second for `secs`, with `systemd(t)` as the reported progress.
    fn run(secs: f64, systemd: impl Fn(f64) -> Option<f32>) -> Vec<f32> {
        let mut bar = Bar::new(0.0);
        (1..=(secs * 30.0) as usize).map(|i| { let t = i as f64 / 30.0; bar.advance(t, t, systemd(t), false) }).collect()
    }

    #[test]
    fn moves_forward_only_and_stays_below_full() {
        for sys in [None, Some(0.0), Some(1.0)] {
            let v = run(120.0, |_| sys);
            assert!(v.windows(2).all(|w| w[1] >= w[0]), "went backwards with systemd {sys:?}");
            assert!(*v.last().unwrap() <= BEFORE_RELEASE_MAX, "full before the release with systemd {sys:?}");
        }
    }

    #[test]
    fn never_stands_still_for_a_second_in_the_first_half_minute() {
        // At 640 px (the 4K bar) a move of one pixel is 1/640; the bar must gain that every second.
        let v = run(30.0, |_| None);
        for second in 1..30 {
            let (a, b) = (v[second * 30 - 1], v[(second + 1) * 30 - 1]);
            assert!(b - a >= 1.0 / 640.0, "no pixel of movement between {second} s and {} s: {a} to {b}", second + 1);
        }
    }

    #[test]
    fn systemd_lifts_the_bar_without_a_jump() {
        // systemd answers at 6 s with progress 0.9: the target jumps to about 0.89, the bar runs there at MAX_SPEED.
        let v = run(10.0, |t| (t >= 6.0).then_some(0.9));
        let step = v.windows(2).map(|w| w[1] - w[0]).fold(0.0f32, f32::max);
        assert!(step <= MAX_SPEED / 30.0 + 1e-4, "one tick moved {step}");
        assert!(v[v.len() - 1] > v[6 * 30 - 1] + 0.1, "systemd's answer did not lift the bar");
    }

    #[test]
    fn release_runs_to_full_quickly() {
        let mut bar = Bar::new(0.0);
        let mut last = 0.0;
        for i in 1..=240 { let t = i as f64 / 30.0; last = bar.advance(t, t, None, false); }
        let started = last;
        let mut t = 8.0;
        let mut ticks = 0;
        while last < 1.0 && ticks < 60 {
            t += 1.0 / 30.0;
            ticks += 1;
            last = bar.advance(t, t, None, true);
        }
        assert_eq!(last, 1.0);
        let secs = ticks as f64 / 30.0;
        assert!(secs <= (1.0 - started as f64) / RELEASE_SPEED as f64 + 0.1, "took {secs} s from {started}");
        assert!(secs < 0.15, "the run to full takes {secs} s; the boot would wait for it");
    }

    #[test]
    fn a_long_stall_of_the_caller_does_not_jump_the_bar() {
        let mut bar = Bar::new(0.0);
        bar.advance(1.0, 1.0, None, false);
        let before = bar.shown;
        let after = bar.advance(11.0, 11.0, None, false);
        assert!(after - before <= MAX_SPEED * 0.25 + 1e-4, "moved {} in one stalled tick", after - before);
    }
}
