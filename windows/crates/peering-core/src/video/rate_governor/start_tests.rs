//! The picture's bitrate while a new link is still showing what it carries.

use super::*;

/// The capacity estimate follows the delivered rate, as it did in the log these figures come from.
fn reading(round_trip_ms: u64, delivered_kbps: u64, backlog: usize) -> Reading {
    Reading {
        ceiling_kbps: 20_000,
        link: LinkReading {
            backlog_bytes: backlog,
            delivery_rate_bytes_per_second: delivered_kbps * 125,
            bandwidth_bytes_per_second: delivered_kbps * 125,
            round_trip: Duration::from_millis(round_trip_ms),
            minimum_round_trip: Duration::from_millis(55),
            ..LinkReading::default()
        },
    }
}

/// A relayed session's first readings, half a second apart: its keyframes swelled the round trip while the link delivered more
/// and more.
const RELAYED_START: [(u64, u64, usize); 10] = [
    (160, 889, 109_516),
    (117, 4_200, 109_665),
    (240, 4_200, 0),
    (244, 4_568, 0),
    (200, 4_568, 0),
    (184, 5_286, 0),
    (181, 5_736, 101_446),
    (190, 5_736, 0),
    (201, 7_029, 0),
    (150, 7_029, 0),
];

/// The target after each of those readings.
fn relayed_start(governor: &mut RateGovernor) -> Vec<u32> {
    RELAYED_START
        .iter()
        .map(|(round_trip, delivered, backlog)| {
            governor.decide(&reading(*round_trip, *delivered, *backlog));
            governor.target_kbps()
        })
        .collect()
}

#[test]
fn keyframes_queueing_on_a_link_that_keeps_delivering_more_do_not_send_the_picture_to_the_floor() {
    let targets = relayed_start(&mut RateGovernor::new(3_000));
    assert!(targets.iter().all(|target| *target >= 2_500), "{targets:?}");
}

#[test]
fn a_link_that_is_queueing_before_it_has_shown_any_speed_is_not_sent_more() {
    let mut governor = RateGovernor::new(3_000);
    for _ in 0..WARM_UP_DECISIONS {
        governor.decide(&reading(160, 0, 0));
    }
    assert_eq!(governor.target_kbps(), 3_000);
}

#[test]
fn once_that_queue_has_drained_the_picture_goes_to_what_the_link_has_shown() {
    let mut governor = RateGovernor::new(3_000);
    relayed_start(&mut governor);
    for _ in 0..=HOLD_DECISIONS {
        governor.decide(&reading(70, 8_857, 0));
    }
    assert!(governor.target_kbps() >= 5_000, "{}", governor.target_kbps());
}

#[test]
fn a_link_that_got_worse_after_showing_more_is_still_cut_all_the_way_down() {
    let mut governor = RateGovernor::new(3_000);
    relayed_start(&mut governor);
    for _ in 0..30 {
        governor.decide(&reading(600, 7_029, 300_000));
    }
    assert!(governor.target_kbps() <= 600, "{}", governor.target_kbps());
}
