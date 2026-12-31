//! What a phone is told when the host turns it away at the hello.

use std::collections::BTreeSet;
use std::sync::Arc;

use peering_wire::framing::MessageKind;
use peering_wire::handshake::ErrorPayload;

use super::actions::{CloseReason, SessionAction};
use super::deps::PairedDevice;
use super::handshake::{HostSession, PROTOCOL_VERSION};
use super::test_support::*;

fn pins_with_the_phone() -> MemoryPins {
    MemoryPins::with_device(PairedDevice {
        id: CLIENT_ID.to_owned(),
        name: CLIENT_NAME.to_owned(),
        public_key: CLIENT_KEY.to_vec(),
        last_seen_unix: 1,
    })
}

fn say_hello(session: &mut HostSession, extra: &str) -> Vec<SessionAction> {
    session.on_frame(role_frame(1));
    session.on_frame(client_hello_json(PROTOCOL_VERSION, CLIENT_ID, extra))
}

fn only_error(actions: &[SessionAction]) -> ErrorPayload {
    let frames = sent_frames(actions);
    assert_eq!(frames.iter().map(|frame| frame.kind).collect::<Vec<_>>(), [MessageKind::Error]);
    serde_json::from_slice(&frames[0].payload).expect("an error payload")
}

#[test]
fn a_phone_is_turned_away_and_not_paired_again_while_the_paired_list_cannot_be_read() {
    let pins = MemoryPins::default();
    pins.set_unreadable(true);
    let mut session = session_with(Arc::new(pins), Some(CLIENT_KEY.to_vec()));
    let actions = say_hello(&mut session, "");
    assert_eq!(only_error(&actions).code, "session");
    assert_eq!(find_close(&actions), Some(&CloseReason::PairedDevicesUnreadable));
    assert!(!actions.iter().any(|action| matches!(action, SessionAction::Emit(_) | SessionAction::Authorized)));
}

#[test]
fn a_readable_list_lets_the_same_phone_in() {
    let mut session = session_with(Arc::new(pins_with_the_phone()), Some(CLIENT_KEY.to_vec()));
    assert!(say_hello(&mut session, "").contains(&SessionAction::Authorized));
}

fn occupied() -> FixedAdmission {
    FixedAdmission { refuses: true, evicting: BTreeSet::from(["tablet".to_owned()]) }
}

#[test]
fn a_paired_phone_is_told_another_device_is_connected_before_it_is_announced() {
    let mut session = session_admitted_by(occupied(), Arc::new(pins_with_the_phone()), Some(CLIENT_KEY.to_vec()));
    let actions = say_hello(&mut session, "");
    assert_eq!(only_error(&actions).code, "anotherDevice");
    assert_eq!(find_close(&actions), Some(&CloseReason::AnotherDeviceConnected));
    assert!(!actions.iter().any(|action| matches!(action, SessionAction::Emit(_) | SessionAction::Authorized)));
}

#[test]
fn a_paired_phone_that_takes_over_is_let_in_and_names_who_it_displaces() {
    let mut session = session_admitted_by(occupied(), Arc::new(pins_with_the_phone()), Some(CLIENT_KEY.to_vec()));
    assert!(say_hello(&mut session, r#","takesOver":true"#).contains(&SessionAction::Authorized));
    assert!(session.rivals_to_evict().contains("tablet"));
}

#[test]
fn a_stranger_cannot_take_over() {
    let mut session = session_admitted_by(occupied(), Arc::new(MemoryPins::default()), Some(CLIENT_KEY.to_vec()));
    let actions = say_hello(&mut session, r#","takesOver":true"#);
    assert_eq!(find_close(&actions), Some(&CloseReason::AnotherDeviceConnected));
}
