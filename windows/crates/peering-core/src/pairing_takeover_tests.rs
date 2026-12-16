//! A phone asking to pair again while its own earlier attempt holds the offer takes it over.

use std::sync::Arc;

use super::*;
use crate::admission::AddressKey;
use crate::session::test_support::MemoryPins;

fn service(pins: Arc<MemoryPins>) -> PairingService {
    PairingService::new("aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", pins)
}

fn address(text: &str) -> Option<AddressKey> {
    Some(AddressKey::of(text.parse().expect("a test address parses")))
}

fn code_event_for(code: &str) -> HostEvent {
    HostEvent::PairingCode { code: code.to_owned(), secret: vec![1], client_name: "Phone".to_owned(), via_relay: false }
}

fn keyed(pairing: &mut PairingService, session: u64, address: Option<AddressKey>, key: &[u8], code: &str, now: f64) {
    pairing.apply_event_from(session, address, Some(key), &code_event_for(code), now);
}

#[test]
fn a_phone_asking_again_takes_over_its_own_abandoned_offer_even_from_another_address() {
    let mut pairing = service(Arc::new(MemoryPins::default()));
    keyed(&mut pairing, 1, address("192.168.1.10"), &[7; 65], "111111", 0.0);
    keyed(&mut pairing, 2, None, &[7; 65], "222222", 5.0);
    let offer = pairing.offer().expect("an offer is shown");
    assert_eq!((offer.code.as_str(), offer.session), ("222222", 2));
    assert!(pairing.is_abandoned(1));
    assert!(!pairing.is_abandoned(2));
}

#[test]
fn another_key_cannot_take_the_offer_or_end_its_session() {
    let mut pairing = service(Arc::new(MemoryPins::default()));
    keyed(&mut pairing, 1, address("192.168.1.10"), &[7; 65], "111111", 0.0);
    keyed(&mut pairing, 2, address("192.168.1.99"), &[8; 65], "222222", 5.0);
    assert_eq!(pairing.offer().map(|offer| offer.code.as_str()), Some("111111"));
    assert!(!pairing.is_abandoned(1));
}

#[test]
fn a_session_without_a_proven_key_cannot_take_an_offer_by_key() {
    let mut pairing = service(Arc::new(MemoryPins::default()));
    keyed(&mut pairing, 1, None, &[7; 65], "111111", 0.0);
    pairing.apply_event(2, None, &code_event_for("222222"), 5.0);
    assert_eq!(pairing.offer().map(|offer| offer.code.as_str()), Some("111111"));
    assert!(!pairing.is_abandoned(1));
}

#[test]
fn taking_the_offer_over_drops_the_earlier_sessions_waiting_approval() {
    let mut pairing = service(Arc::new(MemoryPins::default()));
    keyed(&mut pairing, 1, None, &[7; 65], "111111", 0.0);
    pairing.request_approval(1, "Phone", 1.0).expect("room");
    keyed(&mut pairing, 2, None, &[7; 65], "222222", 5.0);
    assert!(pairing.pending_approvals().is_empty());
}

#[test]
fn a_session_taking_over_with_its_own_key_does_not_abandon_itself() {
    let mut pairing = service(Arc::new(MemoryPins::default()));
    keyed(&mut pairing, 1, None, &[7; 65], "111111", 0.0);
    keyed(&mut pairing, 1, None, &[7; 65], "222222", 5.0);
    assert!(!pairing.is_abandoned(1));
    assert_eq!(pairing.offer().map(|offer| offer.code.as_str()), Some("222222"));
}

#[test]
fn an_abandoned_session_is_forgotten_once_it_has_ended() {
    let mut pairing = service(Arc::new(MemoryPins::default()));
    keyed(&mut pairing, 1, None, &[7; 65], "111111", 0.0);
    keyed(&mut pairing, 2, None, &[7; 65], "222222", 5.0);
    pairing.forget_session(1);
    assert!(!pairing.is_abandoned(1));
    assert_eq!(pairing.offer().map(|offer| offer.session), Some(2));
}
