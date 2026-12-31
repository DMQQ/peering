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
/// While the round trip stays swollen the climb is withheld, but a rate far below the ceiling is probed upward this often: a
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
/// A round trip above the path's minimum by more than this means a buffer somewhere on the path is filling: this PC's own queue
/// stays empty while a phone network's grows.
const NETWORK_QUEUE_TOLERANCE: Duration = Duration::from_millis(50);
/// A smaller queue than the tolerance still counts when it grew on this many decisions running: the trend, not the size, is the
/// early sign.
const RISING_DECISIONS_TO_BACK_OFF: u32 = 2;
/// Two decisions running, not one: a keyframe's own burst swells a single round trip, and cutting on it halved the rate to the
/// floor after every keyframe, where the next keyframe no longer fit.
const SWOLLEN_DECISIONS_TO_CUT: u32 = 2;
const RISING_QUEUE_FLOOR: Duration = Duration::from_millis(30);
const RISING_STEP: Duration = Duration::from_millis(10);
/// The deepest cut a queue buys, and the gentlest. Within the range the cut follows how far the round trip swelled, so a queue
/// of 350 ms drains instead of lingering.
const DEEPEST_CUT: f64 = 0.5;
const GENTLEST_CUT: f64 = 0.85;
/// Decisions after a cut with no climb, so the queue it left can drain before the next probe.
const HOLD_DECISIONS: u32 = 4;
/// Where congestion hit, as a share of the rate it hit at; the climb is slow from here to the knee's expiry.
const KNEE_SHARE: f64 = 0.9;
const KNEE_LIFETIME_DECISIONS: u32 = 40;
/// Growth per decision above the knee.
const CAUTIOUS_CLIMB: f64 = 1.03;
/// A round trip swollen this many decisions running with nothing queued here, whatever the cuts, is not a queue the picture
/// made: a phone's Wi-Fi idling on a trickle of picture answers late, which cut it to the floor and held it there. Only a
/// backlog cuts after that.
const LATE_ANSWER_DECISIONS: u32 = 8;
/// Decisions a rise in the delivered rate counts as proof of room. That rate is a windowed peak: one that stands still may name
/// a capacity the link has lost, one that rises was carried just now.
const PROVEN_DECISIONS: u32 = 8;

#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct RateGovernor {
    floor_kbps: u32,
    target_kbps: u32,
    decisions: u32,
    proven_kbps: u32,
    proven_remaining: u32,
    previous_delivery_rate: u64,
    late_decisions: u32,
    previous_queue_delay: Duration,
    rising_decisions: u32,
    swollen_decisions: u32,
    pushed_back_decisions: u32,
    hold_remaining: u32,
    knee_kbps: Option<u32>,
    decisions_since_cut: u32,
}

/// What one reading says about the path.
enum Pressure {
    Clear,
    /// Not yet a queue, but no reason to climb into one either.
    Swollen,
    Queued,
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
        Self { floor_kbps, target_kbps: starting_kbps.max(floor_kbps), ..Self::default() }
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
        self.decisions += 1;
        let warming_up = self.decisions <= WARM_UP_DECISIONS;
        self.note_proven_capacity(link);
        let pressure = self.pressure(link, warming_up);
        let previous = self.target_kbps;
        let mut next = match pressure {
            Pressure::Queued => self.cut(link),
            Pressure::Swollen if !warming_up => previous,
            _ if self.hold_remaining > 0 => {
                self.hold_remaining -= 1;
                previous
            }
            _ => self.climbed(link, warming_up),
        };
        let pushed_back = !warming_up && !matches!(pressure, Pressure::Clear);
        self.pushed_back_decisions = if pushed_back { self.pushed_back_decisions + 1 } else { 0 };
        // A queue that outlives the cuts is not the stream's own: with the rate already far below the ceiling, probe upward
        // rather than sit at the floor.
        if pushed_back && self.pushed_back_decisions % PROBE_EVERY_DECISIONS == 0 && previous * 2 < ceiling {
            next = next.max(scaled(previous, CLIMB) + 100);
        }
        self.target_kbps = ceiling.min(self.floor_kbps.max(next));
        // Small steps are not worth reconfiguring the encoder for.
        (self.target_kbps.abs_diff(previous) * 20 >= previous).then_some(self.target_kbps)
    }

    fn pressure(&mut self, link: &LinkReading, warming_up: bool) -> Pressure {
        let path_bytes_per_second = link.bandwidth_bytes_per_second.max(link.delivery_rate_bytes_per_second);
        let tolerated = path_bytes_per_second as f64 * QUEUE_TOLERANCE.as_secs_f64();
        let backlogged = link.backlog_bytes > 16_384.max(tolerated as usize);
        let swelling = network_queue_delay(link) > NETWORK_QUEUE_TOLERANCE.max(link.minimum_round_trip / 2);
        self.late_decisions = if swelling && !backlogged { self.late_decisions + 1 } else { 0 };
        let late_answers = self.late_decisions >= LATE_ANSWER_DECISIONS;
        if late_answers {
            // The cuts that came first were not about capacity either, so the knee they set would slow the climb back for nothing.
            self.knee_kbps = None;
        }
        let swollen = swelling && !late_answers;
        self.swollen_decisions = if swollen { self.swollen_decisions + 1 } else { 0 };
        let rising = self.note_queue_trend(link) && !late_answers;
        let queued = backlogged || rising || self.swollen_decisions >= SWOLLEN_DECISIONS_TO_CUT;
        if queued && !warming_up {
            Pressure::Queued
        } else if swollen {
            Pressure::Swollen
        } else {
            Pressure::Clear
        }
    }

    /// True once the queue has grown on enough decisions running to be called a trend.
    fn note_queue_trend(&mut self, link: &LinkReading) -> bool {
        let delay = network_queue_delay(link);
        let growing = delay > RISING_QUEUE_FLOOR && delay.saturating_sub(self.previous_queue_delay) > RISING_STEP;
        self.previous_queue_delay = delay;
        self.rising_decisions = if growing { self.rising_decisions + 1 } else { 0 };
        self.rising_decisions >= RISING_DECISIONS_TO_BACK_OFF
    }

    /// A relayed session's first keyframes swelled the round trip while the link delivered 4, 5, then 7 Mbit/s: four cuts running
    /// left the picture at 400 kbps, with a knee to match that held it there for half a minute.
    fn note_proven_capacity(&mut self, link: &LinkReading) {
        let previous = std::mem::replace(&mut self.previous_delivery_rate, link.delivery_rate_bytes_per_second);
        if previous == 0 || link.delivery_rate_bytes_per_second <= previous {
            self.proven_remaining = self.proven_remaining.saturating_sub(1);
            if self.proven_remaining == 0 {
                self.proven_kbps = 0;
            }
            return;
        }
        self.proven_kbps = share_in_kbps(link.delivery_rate_bytes_per_second, ESTIMATE_SHARE);
        self.proven_remaining = PROVEN_DECISIONS;
        self.knee_kbps = self.knee_kbps.map(|knee| knee.max(self.proven_kbps));
    }

    /// Below what the link delivered and by how far the round trip swelled. The delivery rate is a windowed peak, so on a link
    /// that just got worse it still names the old capacity: the share of the round trip alone brings a deep queue down.
    fn cut(&mut self, link: &LinkReading) -> u32 {
        self.knee_kbps = Some(scaled(self.target_kbps, KNEE_SHARE).max(self.proven_kbps));
        self.decisions_since_cut = 0;
        self.hold_remaining = HOLD_DECISIONS;
        self.rising_decisions = 0;
        self.swollen_decisions = 0;
        let share = if network_queue_delay(link).is_zero() {
            GENTLEST_CUT
        } else {
            (link.minimum_round_trip.as_secs_f64() / link.round_trip.as_secs_f64()).clamp(DEEPEST_CUT, GENTLEST_CUT)
        };
        let delivered = share_in_kbps(link.delivery_rate_bytes_per_second, BACKOFF_SHARE);
        let measured_cap = if delivered > 0 { delivered } else { self.target_kbps / 2 };
        scaled(self.target_kbps, share).min(measured_cap).max(self.target_kbps.min(self.proven_kbps))
    }

    fn climbed(&mut self, link: &LinkReading, warming_up: bool) -> u32 {
        self.decisions_since_cut += 1;
        if self.decisions_since_cut > KNEE_LIFETIME_DECISIONS {
            self.knee_kbps = None;
        }
        // The capacity estimate lets a clear path be used within a second instead of climbing for fifteen.
        let estimate = share_in_kbps(link.bandwidth_bytes_per_second, ESTIMATE_SHARE);
        // While a queue would be ignored, only a measurement raises the rate: a blind climb on a path never seen can flood it.
        let step = if warming_up { self.target_kbps } else { scaled(self.target_kbps, CLIMB) + 100 };
        match self.knee_kbps {
            None => step.max(estimate),
            Some(knee) => {
                let step = if self.target_kbps < knee { step.min(knee) } else { scaled(self.target_kbps, CAUTIOUS_CLIMB) + 50 };
                // The estimate is a windowed peak too, and jumping to it is how the last overload happened.
                step.max(estimate.min(knee))
            }
        }
    }
}

/// How long packets wait in buffers on the path; nothing while its best round trip is unknown.
fn network_queue_delay(link: &LinkReading) -> Duration {
    if link.minimum_round_trip.is_zero() {
        return Duration::ZERO;
    }
    link.round_trip.saturating_sub(link.minimum_round_trip)
}

fn scaled(kbps: u32, factor: f64) -> u32 {
    (f64::from(kbps) * factor) as u32
}

fn share_in_kbps(bytes_per_second: u64, share: f64) -> u32 {
    (bytes_per_second as f64 * 8.0 / 1000.0 * share) as u32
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
mod start_tests;
#[cfg(test)]
mod tests;
