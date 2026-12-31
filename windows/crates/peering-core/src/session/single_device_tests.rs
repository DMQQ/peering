use super::*;

fn peer(client_id: &str, silence_seconds: f64) -> Peer {
    Peer { client_id: client_id.to_owned(), silence_seconds, in_background: false }
}

fn background(client_id: &str, silence_seconds: f64) -> Peer {
    Peer { in_background: true, ..peer(client_id, silence_seconds) }
}

fn admit(evicting: &[&str]) -> Decision {
    Decision::Admit { evicting: evicting.iter().map(|id| (*id).to_owned()).collect() }
}

/// Which of `sessions` end when `newcomer` is let in, or `None` when it is turned away.
fn ended(newcomer: &str, takes_over: bool, sessions: &[Peer]) -> Option<Vec<usize>> {
    match decide(newcomer, sessions, takes_over) {
        Decision::Refuse => None,
        Decision::Admit { evicting } => Some((0..sessions.len()).filter(|index| is_ended_by(newcomer, &evicting, &sessions[*index])).collect()),
    }
}

#[test]
fn a_host_with_nobody_connected_admits_anyone() {
    assert_eq!(decide("b", &[], false), admit(&[]));
}

#[test]
fn a_present_phone_turns_a_second_device_away() {
    assert_eq!(decide("b", &[peer("a", 1.0)], false), Decision::Refuse);
}

#[test]
fn one_present_phone_among_stale_ones_still_refuses() {
    assert_eq!(decide("b", &[peer("a", 40.0), peer("c", 2.0)], false), Decision::Refuse);
}

#[test]
fn a_silent_phone_is_replaced_after_20_seconds_in_the_foreground_and_180_in_the_background() {
    assert_eq!(decide("b", &[peer("a", 19.9)], false), Decision::Refuse);
    assert_eq!(decide("b", &[peer("a", 20.0)], false), admit(&["a"]));
    assert_eq!(decide("b", &[background("a", 179.9)], false), Decision::Refuse);
    assert_eq!(decide("b", &[background("a", 180.0)], false), admit(&["a"]));
}

#[test]
fn a_phone_that_takes_over_ends_the_present_one() {
    assert_eq!(ended("b", true, &[peer("a", 1.0)]), Some(vec![0]));
}

#[test]
fn the_same_phone_on_another_route_is_admitted_and_its_live_session_is_kept() {
    assert_eq!(ended("a", false, &[peer("a", 0.8)]), Some(vec![]));
}

#[test]
fn a_phone_that_comes_back_ends_the_session_it_left_behind() {
    assert_eq!(ended("a", false, &[background("a", 0.5), peer("a", 3.0), peer("a", 2.9)]), Some(vec![0, 1]));
}
