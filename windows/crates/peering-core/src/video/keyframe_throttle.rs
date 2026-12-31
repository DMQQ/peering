//! Keeps keyframe requests from becoming a stream of keyframes. A keyframe is many times the size of a delta, so a viewer that
//! cannot show frames and asks again and again makes the host spend its link on keyframes, which backs the link up and lowers
//! the picture for everyone. A request over the allowance is held until it fits rather than refused, since the viewer still
//! needs it. Mirrors `KeyframeThrottle.swift`, asked by each pass instead of by a timer.

use std::collections::VecDeque;

/// Let through at once: a viewer joining legitimately asks several times in its first second, and holding those delayed the
/// first picture.
const BURST: usize = 3;
const WINDOW_SECONDS: f64 = 3.0;

#[derive(Default)]
pub struct KeyframeThrottle {
    granted: VecDeque<f64>,
    asked: bool,
}

impl KeyframeThrottle {
    /// A request made while another is held is covered by it.
    pub fn ask(&mut self) {
        self.asked = true;
    }

    /// A keyframe made for another reason serves a waiting request too.
    pub fn answered(&mut self) {
        self.asked = false;
    }

    /// True when a request is waiting and the allowance has room for it, which uses it up.
    pub fn grant(&mut self, now: f64) -> bool {
        while self.granted.front().is_some_and(|granted| now - granted >= WINDOW_SECONDS) {
            self.granted.pop_front();
        }
        if !self.asked || self.granted.len() >= BURST {
            return false;
        }
        self.asked = false;
        self.granted.push_back(now);
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ask_at(throttle: &mut KeyframeThrottle, now: f64) -> bool {
        throttle.ask();
        throttle.grant(now)
    }

    #[test]
    fn the_first_three_requests_go_at_once_and_the_next_waits_for_the_oldest_to_leave_the_window() {
        let mut throttle = KeyframeThrottle::default();
        for now in [10.0, 10.25, 10.5] {
            assert!(ask_at(&mut throttle, now), "{now}");
        }
        assert!(!ask_at(&mut throttle, 10.75));
        assert!(!throttle.grant(12.75));
        assert!(throttle.grant(13.0), "held, not refused");
    }

    #[test]
    fn requests_while_one_is_held_are_covered_by_it() {
        let mut throttle = KeyframeThrottle::default();
        for now in [10.0, 10.0, 10.0, 11.0, 12.0] {
            ask_at(&mut throttle, now);
        }
        assert!(throttle.grant(13.0));
        assert!(!throttle.grant(13.25));
    }

    #[test]
    fn a_request_after_the_window_goes_at_once() {
        let mut throttle = KeyframeThrottle::default();
        for _ in 0..3 {
            ask_at(&mut throttle, 10.0);
        }
        assert!(ask_at(&mut throttle, 14.0));
    }

    #[test]
    fn a_flood_is_bounded_to_the_allowance_each_window() {
        let mut throttle = KeyframeThrottle::default();
        // Ten requests a second for thirty seconds.
        let granted = (0..300).filter(|tenth| ask_at(&mut throttle, f64::from(*tenth) / 10.0)).count();
        assert!((27..=31).contains(&granted), "{granted}");
    }
}
