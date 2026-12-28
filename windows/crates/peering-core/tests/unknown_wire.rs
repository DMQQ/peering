//! What a newer phone may send that this build has no name for: a command case, an enum value, a resume source. Each is
//! stepped over and the session kept, while what is malformed still ends it. The host says so in its hello.

mod common;

use common::*;
use peering_core::fakes::input::RecordingInput;
use peering_core::session::actions::{CloseReason, SessionAction};
use peering_core::session::deps::PinStore;
use peering_core::session::dispatch::{on_assembled_command, on_ready_frame, DispatchOutcome, ReadyOutcome};
use peering_core::session::handshake::HostSession;
use peering_core::session::state::HandshakeState;
use peering_wire::command::RemoteCommand;
use peering_wire::framing::{Frame, MessageKind};
use peering_wire::handshake::{ClientHello, ServerHello};
use serde_json::json;

fn paired_host() -> HostSession {
    let pins: std::sync::Arc<dyn PinStore> = std::sync::Arc::new(MemoryPins::with_device(paired_device(&CLIENT_KEY)));
    host_session(pins, Some(CLIENT_KEY.to_vec()), clock_at(0.0))
}

fn open_with(host: &mut HostSession, edit: impl FnOnce(ClientHello) -> ClientHello) -> Vec<SessionAction> {
    host.on_frame(role_frame(CONTROL_ROLE));
    host.on_frame(PairingClient::new().hello_with(edit))
}

fn command_frame(json: &str) -> Frame {
    Frame::new(MessageKind::Command, json.as_bytes().to_vec())
}

#[test]
fn a_command_a_newer_phone_sent_is_skipped_and_the_next_one_still_applies() {
    let mut input = RecordingInput::default();
    let mut source = RecordingSource::default();
    let scroll = RemoteCommand::Scroll { dx: 0.0, dy: 3.0 };
    {
        let mut ctx = dispatch_context(&mut input, &mut source, false);
        for newer in [r#"{"teleport":{"x":1}}"#, r#"{"mouseDown":{"button":7}}"#, r#"{"switchSpace":{"direction":"up"}}"#] {
            assert_eq!(on_ready_frame(&command_frame(newer), &mut ctx), ReadyOutcome::Skipped, "{newer}");
            assert_eq!(on_assembled_command(&command_frame(newer), &mut ctx), ReadyOutcome::Skipped, "{newer}");
        }
        let outcome = on_ready_frame(&encode_json(MessageKind::Command, &scroll), &mut ctx);
        assert_eq!(outcome, ReadyOutcome::Dispatched(DispatchOutcome::Applied));
    }

    assert_eq!(input.applied().iter().map(|(applied, _)| applied).collect::<Vec<_>>(), vec![&scroll]);
    assert!(source.sources.is_empty());
}

#[test]
fn a_known_command_that_is_malformed_still_ends_a_ready_session() {
    let mut input = RecordingInput::default();
    let mut source = RecordingSource::default();
    let mut ctx = dispatch_context(&mut input, &mut source, false);
    for malformed in [r#"{"mouseDown":{}}"#, r#"{"mouseDown":{"button":"left"}}"#, r#"{"teleport":{"#, "{}"] {
        let outcome = on_ready_frame(&command_frame(malformed), &mut ctx);
        assert_eq!(outcome, ReadyOutcome::Close(CloseReason::MalformedPayload(MessageKind::Command)), "{malformed}");
    }
}

#[test]
fn a_resume_source_of_a_kind_a_newer_phone_invented_reads_as_none_and_the_session_starts() {
    let mut host = paired_host();
    let actions = open_with(&mut host, |mut hello| {
        hello.resume_source = Some(json!({"hologram": {"_0": 7}}));
        hello
    });

    assert_eq!(host.state(), HandshakeState::Ready);
    assert!(has_authorised(&actions));
    assert!(!actions.iter().any(|action| matches!(action, SessionAction::ForwardCommand(_))));
}

#[test]
fn a_resume_source_that_is_malformed_still_closes_the_hello() {
    for source in [json!({"display": {"_0": "seven"}}), json!({"display": {}}), json!(7)] {
        let mut host = paired_host();
        let actions = open_with(&mut host, |mut hello| {
            hello.resume_source = Some(source.clone());
            hello
        });
        assert_eq!(close_reason(&actions), Some(CloseReason::MalformedHello), "{source}");
    }
}

#[test]
fn the_host_says_it_skips_what_it_has_no_name_for_and_reads_whether_the_phone_does() {
    let mut silent = paired_host();
    assert!(!silent.peer_skips_unknown_messages());
    let actions = open_with(&mut silent, |hello| hello);
    let hello: ServerHello = decode_json(&sent_of(&actions, MessageKind::ServerHello).expect("a serverHello frame"));
    assert_eq!(hello.skips_unknown_messages, Some(true));
    assert_eq!(hello.protocol_version, 21);
    assert!(!silent.peer_skips_unknown_messages());

    for (said, read) in [(Some(true), true), (Some(false), false)] {
        let mut host = paired_host();
        open_with(&mut host, |mut hello| {
            hello.skips_unknown_messages = said;
            hello
        });
        assert_eq!(host.peer_skips_unknown_messages(), read);
    }
}
