//! What a newer phone may send that this build has no name for: a frame kind, a message case, an enum value. Each is stepped
//! over and the session goes on, while what is malformed still ends it. See docs/protocol.md section 1.

mod support;

use peering_wire::framing::{Frame, MessageKind, UNPROVEN_PEER_FRAME_LIMIT};
use support::*;

/// A frame as a newer phone would put it on the wire, with a kind byte this build has no name for.
fn newer_frame(payload: &[u8]) -> Vec<u8> {
    let mut bytes = (payload.len() as u32 + 1).to_be_bytes().to_vec();
    bytes.push(0x7E);
    bytes.extend_from_slice(payload);
    bytes
}

fn applied(harness: &Harness) -> usize {
    harness.input.lock().expect("the input is not poisoned").applied().len()
}

#[test]
fn a_frame_of_an_unknown_kind_between_two_commands_is_stepped_over_and_both_commands_apply() {
    run(async {
        let harness = harness();
        let mut phone = paired_phone(&harness.runtime).await;
        let before = applied(&harness);

        phone.send_command(&mouse_move(0.25, 0.25)).await;
        phone.send_raw(&newer_frame(b"from a newer build")).await;
        phone.send_command(&mouse_move(0.75, 0.75)).await;
        phone.sync().await;

        assert_eq!(applied(&harness), before + 2);
    });
}

#[test]
fn a_frame_of_an_unknown_kind_before_the_hello_is_stepped_over_and_the_handshake_goes_on() {
    run(async {
        let harness = harness();
        let mut phone = Phone::connect(&harness.runtime, direct_peer());
        phone.send(role_frame(CONTROL_ROLE)).await;
        phone.send_raw(&newer_frame(b"early")).await;
        phone.send(hello()).await;

        assert_eq!(server_hello(&phone.next_of(MessageKind::ServerHello).await).protocol_version, 21);
    });
}

#[test]
fn a_frame_of_an_unknown_kind_past_the_unproven_limit_still_closes_a_peer_that_has_not_authenticated() {
    run(async {
        let harness = harness();
        let mut phone = Phone::connect(&harness.runtime, direct_peer());
        phone.send(role_frame(CONTROL_ROLE)).await;
        phone.send_raw(&newer_frame(&vec![0; UNPROVEN_PEER_FRAME_LIMIT as usize])[..5]).await;
        while phone.try_next().await.is_some() {}
    });
}

#[test]
fn a_message_whose_case_this_build_has_no_name_for_is_skipped_on_every_request_kind() {
    run(async {
        let harness = harness();
        let mut phone = paired_phone(&harness.runtime).await;
        let before = applied(&harness);

        for kind in [MessageKind::Command, MessageKind::TerminalRequest, MessageKind::AgentRequest, MessageKind::PreviewRequest] {
            phone.send(Frame::new(kind, br#"{"hologram":{"depth":3}}"#.to_vec())).await;
            phone.sync().await;
        }
        phone.send(Frame::new(MessageKind::Command, br#"{"mouseDown":{"button":7}}"#.to_vec())).await;
        phone.send(Frame::new(MessageKind::VideoTransport, br#"{"transport":"carrierPigeon","reason":"probe"}"#.to_vec())).await;
        phone.send_command(&mouse_move(0.5, 0.5)).await;
        phone.sync().await;

        assert_eq!(applied(&harness), before + 1);
    });
}

#[test]
fn a_request_of_a_known_kind_that_is_malformed_still_ends_the_session() {
    run(async {
        let harness = harness();
        let mut phone = paired_phone(&harness.runtime).await;
        for kind in [MessageKind::Command, MessageKind::TerminalRequest, MessageKind::AgentRequest, MessageKind::PreviewRequest] {
            phone.send(Frame::new(kind, b"{\"hologram\":".to_vec())).await;
            while phone.try_next().await.is_some() {}
            phone = reconnected_phone(&harness.runtime).await;
        }
    });
}

#[test]
fn the_host_tells_the_phone_that_it_skips_what_it_has_no_name_for() {
    run(async {
        let harness = harness();
        let hello = paired_server_hello(&harness.runtime).await;

        assert_eq!(hello.skips_unknown_messages, Some(true));
        assert_eq!(hello.protocol_version, 21);
    });
}
