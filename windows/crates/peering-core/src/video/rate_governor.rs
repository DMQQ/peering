//! Sets the picture's bitrate from what the transport measures, so the stream never asks more of a link than it carries. A
//! queue of picture datagrams waiting to be sent is the sign the bitrate is above the path: then it drops at once to below
//! what was actually delivered. With no queue it climbs back gradually toward the ceiling the user chose.
//! Mirrors `QuicRateGovernor.swift`.

use std::time::Duration;

use crate::ports::link::LinkReading;

pub const FLOOR_KBPS: u32 = 1_000;
/// Waiting datagrams worth more than this much sending time count as a queue.
const QUEUE_TOLERANCE: Duration = Duration::from_millis(40);
/// Fraction of the measured delivery rate the picture is allowed after a queue.
const BACKOFF_SHARE: f64 = 0.7;
/// Growth per decision while the path keeps up and nothing better is known.
const CLIMB: f64 = 1.08;
/// Share of the congestion controller's capacity estimate the picture may jump to at once when the path is clear.
const ESTIMATE_SHARE: f64 = 0.6;
/// Decisions at the start during which a backlog is ignored: the first keyframe always queues, and read as congestion it sent
/// the bitrate to the floor.
const WARM_UP_DECISIONS: u32 = 3;
/// A round trip above the path's minimum by more than this means a buffer somewhere on the path is filling.
const NETWORK_QUEUE_TOLERANCE: Duration = Duration::from_millis(50);

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RateGovernor {
    decisions: u32,
    target_kbps: u32,
}

/// One decision's input: the link's reading and the most the user asked for.
#[derive(Debug, Clone, Copy)]
pub struct Reading {
    pub ceiling_kbps: u32,
    pub link: LinkReading,
}

impl RateGovernor {
    pub fn new(starting_kbps: u32) -> Self {
        Self { decisions: 0, target_kbps: starting_kbps.max(FLOOR_KBPS) }
    }

    pub fn target_kbps(&self) -> u32 {
        self.target_kbps
    }

    /// One decision. Returns the new target when it changed enough to be worth telling the encoder.
    pub fn decide(&mut self, reading: &Reading) -> Option<u32> {
        let link = &reading.link;
        let ceiling = reading.ceiling_kbps.max(FLOOR_KBPS);
        let path_bytes_per_second = link.bandwidth_bytes_per_second.max(link.delivery_rate_bytes_per_second);
        let tolerated = path_bytes_per_second as f64 * QUEUE_TOLERANCE.as_secs_f64();
        self.decisions += 1;
        let backlogged = link.backlog_bytes > 16_384.max(tolerated as usize);
        let network_delay = link.round_trip.saturating_sub(link.minimum_round_trip);
        let networked = !link.minimum_round_trip.is_zero() && network_delay > NETWORK_QUEUE_TOLERANCE.max(link.minimum_round_trip / 2);
        let warming_up = self.decisions <= WARM_UP_DECISIONS;
        let queued = !warming_up && (backlogged || networked);

        let next = if queued {
            // Below what was actually delivered, and never above where it already was.
            let delivered = (link.delivery_rate_bytes_per_second as f64 * 8.0 / 1000.0 * BACKOFF_SHARE) as u32;
            self.target_kbps.min(FLOOR_KBPS.max(if delivered > 0 { delivered } else { self.target_kbps / 2 }))
        } else {
            // The capacity estimate lets a clear path be used within a second instead of climbing for fifteen.
            let estimate = (link.bandwidth_bytes_per_second as f64 * 8.0 / 1000.0 * ESTIMATE_SHARE) as u32;
            // While a queue would be ignored, only a measurement raises the rate: a blind climb on a path never seen can flood it.
            let climbed = if warming_up { self.target_kbps } else { (f64::from(self.target_kbps) * CLIMB) as u32 + 100 };
            ceiling.min(climbed.max(estimate))
        };
        let previous = self.target_kbps;
        self.target_kbps = ceiling.min(FLOOR_KBPS.max(next));
        // Small steps are not worth reconfiguring the encoder for.
        (self.target_kbps.abs_diff(previous) * 20 >= previous).then_some(self.target_kbps)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn reading(ceiling: u32, backlog: usize, delivered: u64, bandwidth: u64) -> Reading {
        Reading {
            ceiling_kbps: ceiling,
            link: LinkReading {
                backlog_bytes: backlog,
                delivery_rate_bytes_per_second: delivered,
                bandwidth_bytes_per_second: bandwidth,
                ..LinkReading::default()
            },
        }
    }

    fn with_rtt(mut base: Reading, round_trip_ms: u64, minimum_ms: u64) -> Reading {
        base.link.round_trip = Duration::from_millis(round_trip_ms);
        base.link.minimum_round_trip = Duration::from_millis(minimum_ms);
        base
    }

    fn warmed_up(starting: u32, ceiling: u32) -> RateGovernor {
        let mut governor = RateGovernor::new(starting);
        for _ in 0..3 {
            governor.decide(&reading(ceiling, 0, 0, 0));
        }
        governor
    }

    #[test]
    fn the_first_keyframes_backlog_is_not_read_as_congestion() {
        let mut governor = RateGovernor::new(3_000);
        governor.decide(&reading(30_000, 400_000, 250_000, 250_000));
        assert_eq!(governor.target_kbps(), 3_000);
    }

    #[test]
    fn a_path_not_yet_measured_is_not_climbed_blindly_during_the_warm_up() {
        let mut governor = RateGovernor::new(3_000);
        for _ in 0..3 {
            governor.decide(&reading(30_000, 0, 0, 0));
        }
        assert_eq!(governor.target_kbps(), 3_000);
    }

    #[test]
    fn a_clear_path_is_used_up_to_the_capacity_estimate_at_once() {
        let mut governor = RateGovernor::new(2_000);
        // 2.5 MB/s estimated is 20 Mbit/s; 60 % of it is 12 Mbit/s.
        governor.decide(&reading(30_000, 0, 0, 2_500_000));
        assert_eq!(governor.target_kbps(), 12_000);
    }

    #[test]
    fn a_queue_drops_the_bitrate_at_once_to_below_what_the_link_delivered() {
        let mut governor = warmed_up(30_000, 30_000);
        // 1.25 MB/s delivered is 10 Mbit/s; a 400 KB backlog is far past 40 ms of it.
        let changed = governor.decide(&reading(30_000, 400_000, 1_250_000, 1_250_000));
        assert_eq!(changed, Some(7_000));
        assert_eq!(governor.target_kbps(), 7_000);
    }

    #[test]
    fn with_no_queue_the_bitrate_climbs_gradually_and_stops_at_the_ceiling() {
        let mut governor = warmed_up(5_000, 8_000);
        governor.decide(&reading(8_000, 0, 0, 0));
        assert_eq!(governor.target_kbps(), 5_500);
        for _ in 0..20 {
            governor.decide(&reading(8_000, 0, 0, 0));
        }
        assert_eq!(governor.target_kbps(), 8_000);
    }

    #[test]
    fn a_backlog_within_the_tolerated_sending_time_is_not_a_queue() {
        let mut governor = warmed_up(20_000, 30_000);
        // 40 ms of 10 MB/s is 400 KB.
        governor.decide(&reading(30_000, 300_000, 10_000_000, 10_000_000));
        assert!(governor.target_kbps() > 20_000);
    }

    #[test]
    fn the_bitrate_never_goes_below_the_floor_even_when_nothing_was_measured() {
        let mut governor = warmed_up(1_200, 1_200);
        for _ in 0..10 {
            governor.decide(&reading(1_200, 1_000_000, 0, 0));
        }
        assert_eq!(governor.target_kbps(), FLOOR_KBPS);
    }

    #[test]
    fn a_lower_ceiling_takes_effect_on_the_next_decision() {
        let mut governor = RateGovernor::new(30_000);
        assert_eq!(governor.decide(&reading(6_000, 0, 0, 0)), Some(6_000));
    }

    #[test]
    fn a_change_too_small_to_matter_is_not_reported() {
        let mut governor = warmed_up(7_900, 7_900);
        assert_eq!(governor.decide(&reading(8_000, 0, 0, 0)), None);
        assert_eq!(governor.target_kbps(), 8_000);
    }

    #[test]
    fn a_round_trip_swelling_far_past_the_minimum_backs_off_though_the_own_queue_is_empty() {
        let mut governor = warmed_up(8_000, 30_000);
        let changed = governor.decide(&with_rtt(reading(30_000, 0, 1_000_000, 4_000_000), 400, 135));
        assert_eq!(changed, Some(5_600));
    }

    #[test]
    fn an_ordinary_wobble_in_the_round_trip_keeps_climbing() {
        let mut governor = warmed_up(8_000, 30_000);
        governor.decide(&with_rtt(reading(30_000, 0, 1_000_000, 0), 180, 135));
        assert!(governor.target_kbps() > 8_000);
    }
}
