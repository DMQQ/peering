//! Sets the picture's bitrate from what the transport measures, so the stream never asks more of a link than it carries. A
//! queue of picture datagrams waiting to be sent is the sign the bitrate is above the path: then it drops at once to below
//! what was actually delivered. With no queue it climbs back gradually toward the ceiling the user chose.
//! Mirrors `QuicRateGovernor.swift`.

use std::net::IpAddr;
use std::time::Duration;

use crate::ports::link::LinkReading;

/// Low enough for a link that carries a few hundred kilobits: at 1 Mbit/s a relayed session through a congested network queued
/// seconds of picture and was redialled in a loop.
pub const FLOOR_KBPS: u32 = 400;
/// A path both devices share carries a desktop at this rate or better, so a cut there bottomed out at 400 kbps and left the
/// picture smeared for a minute.
pub const SHARED_NETWORK_FLOOR_KBPS: u32 = 3_000;
/// While the network keeps queueing the climb is withheld, but a rate far below the ceiling is probed upward this often: a
/// swollen reading that outlives the stream's own queue otherwise pins the picture at the floor.
const PROBE_EVERY_DECISIONS: u32 = 8;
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
    pushed_back_decisions: u32,
    floor_kbps: u32,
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
        Self::with_floor(starting_kbps, FLOOR_KBPS)
    }

    pub fn with_floor(starting_kbps: u32, floor_kbps: u32) -> Self {
        Self { decisions: 0, pushed_back_decisions: 0, floor_kbps, target_kbps: starting_kbps.max(floor_kbps) }
    }

    /// The floor for a session from `peer`: a peer on a network this PC shares gets the high one. A relayed session has no
    /// address, and a public or Tailscale one is a path that may carry little.
    pub fn floor_for_peer(peer: Option<IpAddr>) -> u32 {
        if peer.is_some_and(|address| is_shared_network(address.to_canonical())) {
            SHARED_NETWORK_FLOOR_KBPS
        } else {
            FLOOR_KBPS
        }
    }

    /// The floor follows the path in use: a session that moves from the relay onto the LAN, or from Wi-Fi to cellular, changes
    /// what the link can be expected to carry. A higher floor lifts the target at once; a lower one lets it fall as it is cut.
    pub fn set_floor_for_peer(&mut self, peer: Option<IpAddr>) {
        self.floor_kbps = Self::floor_for_peer(peer);
        self.target_kbps = self.target_kbps.max(self.floor_kbps);
    }

    pub fn decision_count(&self) -> u32 {
        self.decisions
    }

    pub fn target_kbps(&self) -> u32 {
        self.target_kbps
    }

    /// One decision. Returns the new target when it changed enough to be worth telling the encoder.
    pub fn decide(&mut self, reading: &Reading) -> Option<u32> {
        let link = &reading.link;
        let ceiling = reading.ceiling_kbps.max(self.floor_kbps);
        let path_bytes_per_second = link.bandwidth_bytes_per_second.max(link.delivery_rate_bytes_per_second);
        let tolerated = path_bytes_per_second as f64 * QUEUE_TOLERANCE.as_secs_f64();
        self.decisions += 1;
        let backlogged = link.backlog_bytes > 16_384.max(tolerated as usize);
        let network_delay = link.round_trip.saturating_sub(link.minimum_round_trip);
        let networked = !link.minimum_round_trip.is_zero() && network_delay > NETWORK_QUEUE_TOLERANCE.max(link.minimum_round_trip / 2);
        let warming_up = self.decisions <= WARM_UP_DECISIONS;
        let queued = !warming_up && (backlogged || networked);

        let mut next = if queued {
            // Below what was actually delivered, and never above where it already was.
            let delivered = (link.delivery_rate_bytes_per_second as f64 * 8.0 / 1000.0 * BACKOFF_SHARE) as u32;
            self.target_kbps.min(self.floor_kbps.max(if delivered > 0 { delivered } else { self.target_kbps / 2 }))
        } else {
            // The capacity estimate lets a clear path be used within a second instead of climbing for fifteen.
            let estimate = (link.bandwidth_bytes_per_second as f64 * 8.0 / 1000.0 * ESTIMATE_SHARE) as u32;
            // While a queue would be ignored, only a measurement raises the rate: a blind climb on a path never seen can flood it.
            let climbed = if warming_up { self.target_kbps } else { (f64::from(self.target_kbps) * CLIMB) as u32 + 100 };
            ceiling.min(climbed.max(estimate))
        };
        let previous = self.target_kbps;
        self.pushed_back_decisions = if queued { self.pushed_back_decisions + 1 } else { 0 };
        // A queue that outlives the cuts is not the stream's own: with the rate already far below the ceiling, probe upward
        // rather than sit at the floor.
        if queued && self.pushed_back_decisions % PROBE_EVERY_DECISIONS == 0 && previous * 2 < ceiling {
            next = next.max((f64::from(previous) * CLIMB) as u32 + 100);
        }
        self.target_kbps = ceiling.min(self.floor_kbps.max(next));
        // Small steps are not worth reconfiguring the encoder for.
        (self.target_kbps.abs_diff(previous) * 20 >= previous).then_some(self.target_kbps)
    }
}

/// Private ranges, link-local and unique-local addresses: a network the phone and this PC are both on. Tailscale's range is
/// carrier-grade NAT space and is a tunnel, not a shared network.
fn is_shared_network(address: IpAddr) -> bool {
    match address {
        IpAddr::V4(v4) => v4.is_private() || v4.is_link_local(),
        IpAddr::V6(v6) => {
            let tailscale = v6.segments()[..3] == [0xfd7a, 0x115c, 0xa1e0];
            !tailscale && ((v6.segments()[0] & 0xfe00) == 0xfc00 || (v6.segments()[0] & 0xffc0) == 0xfe80)
        }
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

    #[test]
    fn a_shared_networks_floor_keeps_a_cut_from_starving_the_picture() {
        let mut governor = RateGovernor::with_floor(3_000, SHARED_NETWORK_FLOOR_KBPS);
        for _ in 0..3 {
            governor.decide(&reading(30_000, 0, 0, 0));
        }
        for _ in 0..6 {
            governor.decide(&reading(30_000, 400_000, 50_000, 50_000));
        }
        assert_eq!(governor.target_kbps(), SHARED_NETWORK_FLOOR_KBPS);
    }

    #[test]
    fn a_round_trip_that_stays_swollen_cannot_pin_the_picture_at_the_floor_for_good() {
        let mut governor = warmed_up(FLOOR_KBPS, 20_000);
        let swollen = with_rtt(reading(20_000, 0, 0, 0), 140, 11);
        for _ in 0..PROBE_EVERY_DECISIONS * 3 {
            governor.decide(&swollen);
        }
        assert!(governor.target_kbps() > FLOOR_KBPS);
    }

    #[test]
    fn decisions_are_counted_for_the_log_of_a_held_rate() {
        let mut governor = RateGovernor::new(3_000);
        for _ in 0..5 {
            governor.decide(&reading(30_000, 0, 0, 0));
        }
        assert_eq!(governor.decision_count(), 5);
    }

    #[test]
    fn a_lan_peer_seen_as_a_v4_mapped_address_still_gets_the_lan_floor() {
        assert_eq!(RateGovernor::floor_for_peer("::ffff:192.168.1.9".parse().ok()), SHARED_NETWORK_FLOOR_KBPS);
        assert_eq!(RateGovernor::floor_for_peer("::ffff:203.0.113.5".parse().ok()), FLOOR_KBPS);
    }

    #[test]
    fn the_floor_follows_the_session_from_the_relay_onto_the_lan_and_off_it_again() {
        let mut governor = RateGovernor::with_floor(2_000, FLOOR_KBPS);
        governor.set_floor_for_peer("192.168.1.9".parse().ok());
        assert_eq!(governor.target_kbps(), SHARED_NETWORK_FLOOR_KBPS, "moving onto the LAN lifts a target below its floor");
        governor.set_floor_for_peer("203.0.113.5".parse().ok());
        let queued = Reading {
            ceiling_kbps: 10_000,
            link: LinkReading { backlog_bytes: 3_000_000, delivery_rate_bytes_per_second: 10_000, ..LinkReading::default() },
        };
        for _ in 0..10 {
            governor.decide(&queued);
        }
        assert!(governor.target_kbps() < SHARED_NETWORK_FLOOR_KBPS, "off the LAN a cut is no longer held at 3 Mbit/s");
        assert!(governor.target_kbps() >= FLOOR_KBPS);
    }

    #[test]
    fn only_a_peer_on_a_private_network_gets_the_shared_network_floor() {
        let floor = |text: &str| RateGovernor::floor_for_peer(text.parse().ok());
        for shared in ["192.168.1.20", "10.0.0.4", "172.16.9.1", "169.254.3.4", "fd00::1", "fe80::1"] {
            assert_eq!(floor(shared), SHARED_NETWORK_FLOOR_KBPS, "{shared}");
        }
        for other in ["203.0.113.7", "100.101.102.103", "2001:db8::1", "fd7a:115c:a1e0::1"] {
            assert_eq!(floor(other), FLOOR_KBPS, "{other}");
        }
        assert_eq!(RateGovernor::floor_for_peer(None), FLOOR_KBPS, "a relayed session has no address");
    }
}
