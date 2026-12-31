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
fn a_round_trip_swelling_far_past_the_minimum_backs_off_by_how_far_it_swelled_though_the_own_queue_is_empty() {
    let mut governor = warmed_up(8_000, 30_000);
    let swelling = with_rtt(reading(30_000, 0, 1_000_000, 4_000_000), 400, 135);
    assert_eq!(governor.decide(&swelling), None, "one swollen round trip holds rather than cuts");
    // 135 / 400 is below the deepest cut, so half; the delivered rate alone (5 600) would have cut less.
    assert_eq!(governor.decide(&swelling), Some(4_000));
}

/// A megabyte a second delivered over a path whose best round trip is 53 ms.
fn swollen(round_trip_ms: u64) -> Reading {
    with_rtt(reading(30_000, 0, 1_000_000, 0), round_trip_ms, 53)
}

/// Eight megabits cut by two swollen round trips, with the queue drained and the hold after the cut over.
fn cut_and_drained() -> RateGovernor {
    let mut governor = warmed_up(8_000, 30_000);
    governor.decide(&swollen(400));
    governor.decide(&swollen(400));
    for _ in 0..HOLD_DECISIONS {
        governor.decide(&swollen(55));
    }
    governor
}

#[test]
fn a_keyframes_single_swollen_round_trip_holds_the_rate_instead_of_halving_it() {
    let mut governor = warmed_up(8_000, 30_000);
    governor.decide(&swollen(400));
    assert_eq!(governor.target_kbps(), 8_000);
    governor.decide(&swollen(60));
    assert!(governor.target_kbps() > 8_000);
}

#[test]
fn a_deep_queue_is_cut_by_its_depth_even_when_the_delivered_rate_is_a_stale_peak() {
    let mut governor = warmed_up(7_921, 30_000);
    // 11.6 Mbit/s still reported as delivered, a round trip of 411 ms against a minimum of 53.
    let stale = with_rtt(reading(30_000, 0, 1_453_375, 0), 411, 53);
    governor.decide(&stale);
    governor.decide(&stale);
    assert_eq!(governor.target_kbps(), 3_960);
}

#[test]
fn after_a_cut_the_bitrate_holds_while_the_queue_drains_then_climbs_again() {
    let mut governor = cut_and_drained();
    assert_eq!(governor.target_kbps(), 4_000);
    governor.decide(&swollen(55));
    assert!(governor.target_kbps() > 4_000);
}

#[test]
fn the_capacity_estimate_cannot_jump_past_where_congestion_last_hit() {
    let mut governor = cut_and_drained();
    // 2.5 MB/s would be 12 000 kbps at 60 %, well past nine tenths of the 8 000 the overload was at.
    governor.decide(&with_rtt(reading(30_000, 0, 1_000_000, 2_500_000), 55, 53));
    assert_eq!(governor.target_kbps(), 7_200);
}

#[test]
fn above_the_knee_the_climb_is_cautious_and_the_knee_is_forgotten_after_a_while() {
    let mut governor = cut_and_drained();
    for _ in 0..12 {
        governor.decide(&swollen(55));
    }
    let near_knee = governor.target_kbps();
    assert!(near_knee >= 7_200, "{near_knee}");
    governor.decide(&swollen(55));
    assert!(governor.target_kbps() <= near_knee * 103 / 100 + 50);
    for _ in 0..KNEE_LIFETIME_DECISIONS {
        governor.decide(&with_rtt(reading(30_000, 0, 1_000_000, 2_500_000), 55, 53));
    }
    assert!(governor.target_kbps() >= 12_000, "the estimate counts again");
}

#[test]
fn a_queue_growing_on_two_decisions_running_backs_off_before_it_passes_the_tolerance() {
    let mut governor = warmed_up(8_000, 30_000);
    // Minimum 120 ms: the tolerance is 60 ms, and the queue grows 35 then 48 ms, under it both times.
    governor.decide(&with_rtt(reading(30_000, 0, 1_000_000, 0), 155, 120));
    assert!(governor.target_kbps() > 8_000);
    governor.decide(&with_rtt(reading(30_000, 0, 1_000_000, 0), 168, 120));
    assert!(governor.target_kbps() < 8_000);
}

#[test]
fn a_single_bump_in_the_round_trip_is_not_a_trend() {
    let mut governor = warmed_up(8_000, 30_000);
    for round_trip in [95, 60, 95] {
        governor.decide(&swollen(round_trip));
    }
    assert!(governor.target_kbps() > 8_000);
}

#[test]
fn a_late_answering_phone_on_a_trickle_of_picture_does_not_hold_the_rate_at_the_floor() {
    let mut governor = warmed_up(400, 20_000);
    // 4 Mbit/s delivered, a round trip of 150 ms against a minimum of 7, nothing queued here.
    for _ in 0..30 {
        governor.decide(&with_rtt(reading(20_000, 0, 520_000, 0), 150, 7));
    }
    assert!(governor.target_kbps() >= 2_000);
}

#[test]
fn a_backlog_still_cuts_the_rate_however_much_room_the_path_seems_to_have() {
    let mut governor = warmed_up(1_000, 20_000);
    governor.decide(&with_rtt(reading(20_000, 300_000, 2_000_000, 0), 150, 7));
    assert!(governor.target_kbps() < 1_000);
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
