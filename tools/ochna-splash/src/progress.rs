// OCHNA-D6: how far the splash's progress bar is filled (SPEC phase 6 round 2 criterion 3).
//! Two sources, the larger wins, and the bar only moves forward:
//! * time: `time_estimate`, a curve from the splash's start that never stops climbing, so the bar still creeps
//!   when systemd reports nothing (the initramfs has no systemd, and a hung boot should not look frozen);
//! * systemd: `Manager.Progress` (the share of queued jobs that are done), read once the real root is mounted,
//!   mapped to the second part of the bar by `systemd_estimate`.
//!
//! Three phases (`Phase`). Before the greeter starts the bar heads for the larger source, below
//! `BEFORE_RELEASE_MAX`, and creeps on at `IDLE_CREEP` when it has caught up, so it never stands still between two
//! answers of systemd. When the greeter is about to start and the compositor has no backdrop frame to continue from
//! (it fades the screen to its own colour) the bar runs to full at `RELEASE_SPEED` first; with a backdrop frame it
//! creeps to `LINGER_TARGET` until the compositor's first frame replaces it.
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
/// Fastest the bar may move toward a target, per second: a jump of the target (systemd answering after a gap) is
/// spread over time. P50 run 31 (clip #71) showed 0.8 turning systemd's first answer into a visible jump (29 % to
/// 57 % in 0.5 s); 0.3 makes the same change a ramp of about a second.
pub const MAX_SPEED: f32 = 0.3;
/// Speed of the final run to full, per second.
pub const RELEASE_SPEED: f32 = 4.0;
/// When the bar has reached everything known (the time curve and systemd's last answer), it still creeps on at this
/// speed up to IDLE_CAP, so it does not stand still between two answers of systemd (run 31: about 1 s at 57 %).
pub const IDLE_CREEP: f32 = 0.04;
pub const IDLE_CAP: f32 = 0.90;
/// After the splash gave up DRM master with a compositor backdrop on disk (`Phase::Lingering`) the bar heads for
/// LINGER_TARGET slowly: the compositor's first frame comes about 2 s after the release (run 31: 6.97 s to 9.12 s)
/// and replaces the splash while the bar is still moving, so it never shows a stopped bar.
pub const LINGER_TARGET: f32 = 0.99;
pub const LINGER_SPEED: f32 = 0.12;

/// Where the splash is in its life, which decides where the bar heads.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Phase {
    /// The greeter has not started: the time curve and systemd's progress, below `BEFORE_RELEASE_MAX`.
    Before,
    /// The greeter is about to start and no compositor backdrop is on disk (the screen fades to the stock colour):
    /// run to full at `RELEASE_SPEED`.
    Releasing,
    /// Master is given up, the compositor's backdrop is on disk: creep to `LINGER_TARGET` until the compositor's
    /// first frame replaces ours.
    Lingering,
}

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
    /// Manager.Progress if known, `phase` where the splash is in its life. Returns the fill 0..=1.
    /// One step never covers more than 0.25 s of movement, so a long stall of the caller (a slow card probe) does
    /// not make the bar jump. The fill never goes back.
    pub fn advance(&mut self, now: f64, since_start: f64, systemd: Option<f32>, phase: Phase) -> f32 {
        let dt = (now - self.at).clamp(0.0, 0.25) as f32;
        self.at = now;
        let next = match phase {
            Phase::Releasing => (self.shown + RELEASE_SPEED * dt).min(1.0),
            Phase::Lingering => (self.shown + LINGER_SPEED * dt).min(LINGER_TARGET),
            Phase::Before => {
                let t = time_estimate(since_start);
                let s = systemd.map_or(0.0, systemd_estimate);
                let target = t.max(s).min(BEFORE_RELEASE_MAX);
                if self.shown >= target {
                    (self.shown + IDLE_CREEP * dt).min(IDLE_CAP)
                } else {
                    (self.shown + MAX_SPEED * dt).min(target)
                }
            }
        };
        self.shown = next.max(self.shown);
        self.shown
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Run the bar at 30 ticks a second for `secs`, with `systemd(t)` as the reported progress.
    fn run(secs: f64, systemd: impl Fn(f64) -> Option<f32>) -> Vec<f32> {
        let mut bar = Bar::new(0.0);
        (1..=(secs * 30.0) as usize).map(|i| { let t = i as f64 / 30.0; bar.advance(t, t, systemd(t), Phase::Before) }).collect()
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
        for i in 1..=240 { let t = i as f64 / 30.0; last = bar.advance(t, t, None, Phase::Before); }
        let started = last;
        let mut t = 8.0;
        let mut ticks = 0;
        while last < 1.0 && ticks < 60 {
            t += 1.0 / 30.0;
            ticks += 1;
            last = bar.advance(t, t, None, Phase::Releasing);
        }
        assert_eq!(last, 1.0);
        let secs = ticks as f64 / 30.0;
        assert!(secs <= (1.0 - started as f64) / RELEASE_SPEED as f64 + 0.1, "took {secs} s from {started}");
        assert!(secs < 0.15, "the run to full takes {secs} s; the boot would wait for it");
    }

    #[test]
    fn a_long_stall_of_the_caller_does_not_jump_the_bar() {
        let mut bar = Bar::new(0.0);
        bar.advance(1.0, 1.0, None, Phase::Before);
        let before = bar.shown;
        let after = bar.advance(11.0, 11.0, None, Phase::Before);
        assert!(after - before <= MAX_SPEED * 0.25 + 1e-4, "moved {} in one stalled tick", after - before);
    }

    #[test]
    fn the_first_answer_of_systemd_is_a_ramp_not_a_jump() {
        // P50 run 31 (clip #71): systemd first answered 0.369 about 2.4 s after the splash started, the target went
        // from 0.29 to 0.57 and the old speed (0.8) drew it as 29 % to 57 % in half a second. No half second may gain
        // more than 16 % now (MAX_SPEED 0.3 gives 15 %); this fails with MAX_SPEED 0.8.
        let v = run(8.0, |t| (t >= 2.4).then_some(0.369));
        let half_second = 15;
        let worst = (half_second..v.len()).map(|i| v[i] - v[i - half_second]).fold(0.0f32, f32::max);
        assert!(worst <= 0.16, "a half second gained {worst}");
        assert!(v[(4.5 * 30.0) as usize] >= 0.55, "the bar did not get to systemd's level in time");
    }

    #[test]
    fn lingering_creeps_to_its_target_and_never_past_it() {
        let mut bar = Bar::new(0.0);
        let mut last = 0.0;
        for i in 1..=210 { let t = i as f64 / 30.0; last = bar.advance(t, t, Some(0.94), Phase::Before); }
        let at_release = last;
        let mut prev = last;
        for i in 1..=900 {
            let t = 7.0 + i as f64 / 30.0;
            last = bar.advance(t, t, Some(1.0), Phase::Lingering);
            assert!(last >= prev, "went backwards while lingering");
            prev = last;
            assert!(last <= LINGER_TARGET, "past the linger target: {last}");
        }
        assert!(last > at_release, "did not move while lingering");
        assert!((last - LINGER_TARGET).abs() < 1e-4, "did not reach the target in 30 s: {last}");
    }

    #[test]
    fn lingering_moves_a_pixel_every_second_until_the_target() {
        // 640 px bar: a pixel is 1/640. From 0.8 at LINGER_SPEED the target is 1.5 s away; each second must move.
        let mut bar = Bar::new(0.0);
        for i in 1..=300 { let t = i as f64 / 30.0; bar.advance(t, t, Some(0.8), Phase::Before); }
        let (a, mut t) = (bar.shown, 10.0);
        for _ in 0..30 { t += 1.0 / 30.0; bar.advance(t, t, Some(1.0), Phase::Lingering); }
        assert!(bar.shown - a >= 1.0 / 640.0, "no pixel of movement in the first second: {a} to {}", bar.shown);
    }

    #[test]
    fn idle_creep_moves_the_bar_while_waiting_for_the_next_answer() {
        // systemd answers 0.369 at 3.6 s then nothing until 5.7 s: the time curve is far below the bar by then, so
        // the bar sits at its target; it must still gain a pixel every second until IDLE_CAP.
        let v = run(8.0, |t| (t >= 3.6).then_some(0.369));
        for second in 4..7 {
            let (a, b) = (v[second * 30 - 1], v[(second + 1) * 30 - 1]);
            assert!(b - a >= 1.0 / 640.0, "stood still between {second} s and {} s: {a} to {b}", second + 1);
        }
        assert!(*v.last().unwrap() <= IDLE_CAP + MAX_SPEED / 30.0, "the creep went past its cap");
    }
}
