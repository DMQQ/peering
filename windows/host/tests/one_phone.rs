//! One phone drives the PC at a time: a second device is turned away, and a paired one may say it takes over.

mod support;

use peering_host::runtime::PeerInfo;
use peering_wire::command::{Modifiers, RemoteCommand};
use peering_wire::framing::MessageKind;
use peering_wire::handshake::{ClientHello, ClientStatePayload, ErrorPayload};
use support::*;

const TABLET_ID: &str = "99999999-2222-3333-4444-555555555555";
const TABLET_KEY: [u8; 65] = [0x7A; 65];

/// A host that has already paired with the phone and with a tablet.
fn harness_of_two() -> Harness {
    let device = |id: &str, key: &[u8]| format!(r#"{{"id":"{id}","name":"{id}","public_key":"{}","last_seen_unix":1}}"#, hex::encode(key));
    let list = format!("[{},{}]", device(CLIENT_ID, &CLIENT_KEY), device(TABLET_ID, &TABLET_KEY));
    harness_with_stored_secret("pairedDevices", list.as_bytes())
}

fn tablet_peer() -> PeerInfo {
    PeerInfo { public_key: Some(TABLET_KEY.to_vec()), ..direct_peer() }
}

/// Says hello as `client_id` from `peer` and returns once the host has let it in or turned it away.
async fn arrive(harness: &Harness, peer: PeerInfo, client_id: &str, takes_over: bool) -> (Phone, MessageKind) {
    let mut phone = Phone::connect(&harness.runtime, peer);
    phone.send(role_frame(CONTROL_ROLE)).await;
    let hello = ClientHello { takes_over: takes_over.then_some(true), ..decode_json(&hello_from(client_id)) };
    phone.send_json(MessageKind::ClientHello, &hello).await;
    let first = phone.next().await;
    if first.kind == MessageKind::Error {
        assert_eq!(decode_json::<ErrorPayload>(&first).code, "anotherDevice");
        assert!(phone.try_next().await.is_none(), "a phone turned away is let go");
        return (phone, first.kind);
    }
    if server_hello(&first).already_paired {
        phone.next_of(MessageKind::Catalog).await;
    }
    (phone, first.kind)
}

async fn assert_ended(mut phone: Phone) {
    while phone.try_next().await.is_some() {}
}

fn connected(harness: &Harness) -> usize {
    harness.runtime.snapshot().connected_clients
}

#[test]
fn a_second_paired_device_is_turned_away_and_the_first_goes_on() {
    run_paused(async {
        let harness = harness_of_two();
        let mut phone = reconnected_phone(&harness.runtime).await;
        let (_tablet, answer) = arrive(&harness, tablet_peer(), TABLET_ID, false).await;
        assert_eq!(answer, MessageKind::Error);
        phone.sync().await;
        assert_eq!(connected(&harness), 1);
    });
}

#[test]
fn a_paired_device_that_takes_over_ends_the_first_and_lifts_what_it_held() {
    run_paused(async {
        let harness = harness_of_two();
        let mut phone = reconnected_phone(&harness.runtime).await;
        phone.send_command(&RemoteCommand::KeyDown { key_code: 0x10, modifiers: Modifiers::NONE }).await;
        phone.sync().await;

        let (mut tablet, answer) = arrive(&harness, tablet_peer(), TABLET_ID, true).await;

        assert_eq!(answer, MessageKind::ServerHello);
        assert_eq!(connected(&harness), 1);
        let lifted = harness.input.lock().expect("the input is not poisoned").applied().iter().filter(|(command, _)| matches!(command, RemoteCommand::KeyUp { key_code: 0x10, .. })).count();
        assert_eq!(lifted, 1);
        assert_ended(phone).await;
        tablet.sync().await;
        assert!(harness.capture.lock().expect("the capture is not poisoned").running_display().is_some(), "the tablet has a picture");
    });
}

#[test]
fn a_stranger_that_says_it_takes_over_is_turned_away() {
    run_paused(async {
        let harness = harness();
        let mut phone = paired_phone(&harness.runtime).await;
        let (_stranger, answer) = arrive(&harness, tablet_peer(), TABLET_ID, true).await;
        assert_eq!(answer, MessageKind::Error);
        assert!(harness.runtime.pairing_offer().is_none());
        phone.sync().await;
    });
}

#[test]
fn a_device_gone_quiet_is_replaced_without_asking() {
    run_paused(async {
        let harness = harness_of_two();
        let phone = reconnected_phone(&harness.runtime).await;
        harness.clock.advance(20.0);
        let (mut tablet, answer) = arrive(&harness, tablet_peer(), TABLET_ID, false).await;
        assert_eq!(answer, MessageKind::ServerHello);
        assert_ended(phone).await;
        tablet.sync().await;
    });
}

#[test]
fn a_phone_that_only_left_the_foreground_keeps_its_place() {
    run_paused(async {
        let harness = harness_of_two();
        let mut phone = reconnected_phone(&harness.runtime).await;
        phone.send_json(MessageKind::ClientState, &ClientStatePayload { background: true }).await;
        phone.sync().await;
        harness.clock.advance(50.0);
        let (_tablet, answer) = arrive(&harness, tablet_peer(), TABLET_ID, false).await;
        assert_eq!(answer, MessageKind::Error);
    });
}

#[test]
fn the_same_phone_coming_back_ends_the_session_it_left_behind() {
    run_paused(async {
        let harness = harness_of_two();
        let left_behind = reconnected_phone(&harness.runtime).await;
        harness.clock.advance(3.0);
        let mut phone = reconnected_phone(&harness.runtime).await;
        assert_eq!(connected(&harness), 1);
        assert_ended(left_behind).await;
        phone.sync().await;
    });
}

#[test]
fn the_same_phone_on_a_second_route_keeps_both_while_they_are_live() {
    run_paused(async {
        let harness = harness_of_two();
        let mut lan = reconnected_phone(&harness.runtime).await;
        let mut relay = reconnected_phone(&harness.runtime).await;
        lan.sync().await;
        relay.sync().await;
        assert_eq!(connected(&harness), 2);
    });
}

#[test]
fn a_device_is_let_in_once_the_first_has_left() {
    run_paused(async {
        let harness = harness_of_two();
        drop(reconnected_phone(&harness.runtime).await);
        until(|| (connected(&harness) == 0).then_some(())).await;
        let (_tablet, answer) = arrive(&harness, tablet_peer(), TABLET_ID, false).await;
        assert_eq!(answer, MessageKind::ServerHello);
    });
}
