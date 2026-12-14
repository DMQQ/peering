use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use peering_wire::terminal::{TerminalAttentionKind, TerminalEvent, TerminalRequest};

use super::tests::{create, events, input, rig, Rig, ALICE, BOB};
use super::*;

fn outputs(poll: &Poll) -> Vec<&[u8]> {
    poll.events
        .iter()
        .filter_map(|outbound| match &outbound.event {
            TerminalEvent::Output { data, .. } => Some(data.as_slice()),
            _ => None,
        })
        .collect()
}

#[test]
fn everything_a_shell_printed_in_one_poll_is_one_event() {
    let mut rig = rig();
    create(&mut rig, ALICE);
    for line in ["one\r\n", "two\r\n", "three\r\n"] {
        rig.shells.shell(0).print(line.as_bytes());
    }
    assert_eq!(outputs(&rig.manager.poll()), [b"one\r\ntwo\r\nthree\r\n".as_slice()]);
    assert!(rig.manager.poll().events.is_empty());
}

#[test]
fn a_burst_of_output_is_split_into_events_of_at_most_32_kib() {
    let mut rig = rig();
    create(&mut rig, ALICE);
    rig.shells.shell(0).print(&vec![b'x'; 150 * 1024]);
    let poll = rig.manager.poll();
    let sizes: Vec<usize> = outputs(&poll).iter().map(|data| data.len()).collect();
    assert_eq!(sizes, [32 * 1024, 32 * 1024, 32 * 1024, 32 * 1024, 22 * 1024]);
}

#[test]
fn the_largest_encoded_output_frame_stays_under_the_64_kib_rule() {
    let mut rig = rig();
    create(&mut rig, ALICE);
    rig.shells.shell(0).print(&(0..=255u8).cycle().take(200 * 1024).collect::<Vec<u8>>());
    let poll = rig.manager.poll();
    let largest = poll
        .events
        .iter()
        .map(|outbound| serde_json::to_vec(&outbound.event).expect("an event serialises").len())
        .max()
        .expect("output was produced");
    assert!(largest < 64 * 1024, "the largest encoded event is {largest} bytes");
}

#[test]
fn a_reconnecting_client_is_sent_its_snapshot_then_the_history() {
    let mut rig = rig();
    let id = create(&mut rig, ALICE);
    rig.shells.shell(0).print(b"hello\r\n");
    rig.manager.poll();
    assert!(rig.manager.disconnect(ALICE));
    rig.shells.shell(0).print(b"while away\r\n");
    assert!(rig.manager.poll().events.is_empty(), "nobody is listening");
    let replay = events(rig.manager.handle(ALICE, &TerminalRequest::List {}));
    assert!(matches!(replay[0], TerminalEvent::Snapshot { .. }));
    assert_eq!(replay[1..], [TerminalEvent::Output { session_id: id, data: b"hello\r\nwhile away\r\n".to_vec() }]);
}

#[test]
fn the_history_is_bounded_and_keeps_the_newest_bytes() {
    let mut rig = rig();
    create(&mut rig, ALICE);
    rig.shells.shell(0).print(&vec![b'a'; 600 * 1024]);
    rig.shells.shell(0).print(&vec![b'b'; 100 * 1024]);
    rig.manager.poll();
    let replay = events(rig.manager.handle(ALICE, &TerminalRequest::List {}));
    let history: Vec<u8> = replay
        .iter()
        .flat_map(|event| match event {
            TerminalEvent::Output { data, .. } => data.clone(),
            _ => Vec::new(),
        })
        .collect();
    assert!(history.len() <= 512 * 1024 + 64 * 1024, "kept {} bytes", history.len());
    assert!(history.ends_with(&[b'b'; 100 * 1024]));
}

#[test]
fn history_is_replayed_only_to_the_owner() {
    let mut rig = rig();
    create(&mut rig, ALICE);
    rig.shells.shell(0).print(b"secret\r\n");
    rig.manager.poll();
    let theirs = events(rig.manager.handle(BOB, &TerminalRequest::List {}));
    assert_eq!(theirs, vec![TerminalEvent::Snapshot { terminals: Vec::new() }]);
}

#[test]
fn output_goes_only_to_the_client_that_owns_the_terminal() {
    let mut rig = rig();
    create(&mut rig, ALICE);
    rig.manager.handle(BOB, &TerminalRequest::List {});
    rig.shells.shell(0).print(b"x");
    let poll = rig.manager.poll();
    assert!(poll.events.iter().all(|outbound| outbound.client_id == ALICE));
}

#[test]
fn a_shell_that_ends_reports_its_status_after_its_last_output() {
    let mut rig = rig();
    let id = create(&mut rig, ALICE);
    rig.shells.shell(0).print(b"bye\r\n");
    rig.shells.shell(0).exit(3);
    let poll = rig.manager.poll();
    let kinds: Vec<&TerminalEvent> = poll.events.iter().map(|outbound| &outbound.event).collect();
    assert_eq!(kinds[0], &TerminalEvent::Output { session_id: id.clone(), data: b"bye\r\n".to_vec() });
    assert_eq!(kinds[1], &TerminalEvent::Exited { session_id: id.clone(), status: 3 });
    assert!(rig.manager.poll().events.is_empty(), "an exit is reported once");
    assert!(input(&mut rig, ALICE, &id, "a")[0] != TerminalEvent::Closed { session_id: id.clone() });
    let listed = events(rig.manager.handle(ALICE, &TerminalRequest::List {}));
    let TerminalEvent::Snapshot { terminals } = &listed[0] else { panic!("a snapshot comes first") };
    assert!(!terminals[0].is_running);
}

#[test]
fn a_prompt_in_the_output_raises_attention_once() {
    let mut rig = rig();
    let id = create(&mut rig, ALICE);
    rig.shells.shell(0).print(b"Continue? [y/N] ");
    let poll = rig.manager.poll();
    let expected = TerminalEvent::Attention {
        session_id: id.clone(),
        kind: TerminalAttentionKind::Confirmation,
        message: "Continue? [y/N]".to_owned(),
    };
    assert_eq!(poll.events.last().map(|outbound| &outbound.event), Some(&expected));
    rig.shells.shell(0).print(b"Continue? [y/N] ");
    assert!(!rig.manager.poll().events.iter().any(|outbound| matches!(outbound.event, TerminalEvent::Attention { .. })));
    input(&mut rig, ALICE, &id, "y\r");
    rig.manager.poll();
    rig.shells.shell(0).print(b"Password: ");
    let poll = rig.manager.poll();
    assert!(matches!(
        poll.events.last().map(|outbound| &outbound.event),
        Some(TerminalEvent::Attention { kind: TerminalAttentionKind::Password, .. })
    ));
}

#[test]
fn a_finished_command_is_reported_with_its_command_and_duration() {
    let mut rig = rig();
    let id = create(&mut rig, ALICE);
    let marker = format!("\x1b]9999;65500;1;{}\x07", STANDARD.encode("cargo build"));
    rig.shells.shell(0).print(marker.as_bytes());
    let poll = rig.manager.poll();
    let expected = TerminalEvent::CommandFinished {
        session_id: id,
        command: Some("cargo build".to_owned()),
        duration: 65.5,
        exit_status: 1,
    };
    assert_eq!(poll.events.last().map(|outbound| &outbound.event), Some(&expected));
}

#[test]
fn a_prompt_while_nobody_is_connected_is_pushed_to_the_registered_phone() {
    let mut rig = rig();
    let id = create(&mut rig, ALICE);
    rig.manager.handle(ALICE, &TerminalRequest::RegisterPushToken { token: vec![0xBE, 0xEF] });
    assert!(rig.manager.disconnect(ALICE));
    rig.shells.shell(0).print(b"[sudo] password for me: ");
    let poll = rig.manager.poll();
    assert!(poll.events.is_empty());
    assert_eq!(poll.pushes, vec![PushAlert {
        token: "beef".to_owned(),
        title: "Terminal needs you".to_owned(),
        message: "[sudo] password for me:".to_owned(),
    }]);
    let marker = format!("\x1b]9999;7000;0;{}\x07", STANDARD.encode("make"));
    rig.shells.shell(0).print(marker.as_bytes());
    let pushes = rig.manager.poll().pushes;
    assert_eq!(pushes[0].title, "Terminal finished");
    assert_eq!(pushes[0].message, "\u{201C}make\u{201D} finished after 7s.");
    assert!(!id.is_empty());
}

#[test]
fn nothing_is_pushed_to_a_connected_phone_or_to_one_without_a_token() {
    let mut rig = rig();
    create(&mut rig, ALICE);
    rig.manager.handle(ALICE, &TerminalRequest::RegisterPushToken { token: vec![1] });
    rig.shells.shell(0).print(b"Password: ");
    assert!(rig.manager.poll().pushes.is_empty());
    assert!(rig.manager.disconnect(ALICE));
    rig.manager.handle(ALICE, &TerminalRequest::RegisterPushToken { token: Vec::new() });
    assert!(rig.manager.disconnect(ALICE));
    rig.shells.shell(0).print(b"Password: ");
    assert!(rig.manager.poll().pushes.is_empty());
}

#[test]
fn dropping_the_manager_ends_the_running_shells() {
    let rig = rig();
    let shells = rig.shells.clone();
    let mut rig = rig;
    create(&mut rig, ALICE);
    drop(rig);
    assert!(shells.shell(0).state().killed);
}

const DAY_SECONDS: f64 = 24.0 * 60.0 * 60.0;

fn left_with_a_token_and_a_prompt_waiting(rig: &mut Rig) {
    create(rig, ALICE);
    rig.manager.handle(ALICE, &TerminalRequest::RegisterPushToken { token: vec![0xBE, 0xEF] });
    assert!(rig.manager.disconnect(ALICE));
    rig.shells.shell(0).print(b"[sudo] password for me: ");
}

#[test]
fn a_phone_that_left_within_a_day_is_still_pushed_to() {
    let mut rig = rig();
    left_with_a_token_and_a_prompt_waiting(&mut rig);
    rig.clock.advance(DAY_SECONDS);
    assert_eq!(rig.manager.poll().pushes.len(), 1);
}

#[test]
fn a_phone_gone_for_more_than_a_day_is_pushed_nothing() {
    let mut rig = rig();
    left_with_a_token_and_a_prompt_waiting(&mut rig);
    rig.clock.advance(DAY_SECONDS + 1.0);
    assert!(rig.manager.poll().pushes.is_empty(), "an uninstalled app would be notified for ever");
    assert!(rig.manager.push_tokens().is_empty());
    assert_eq!(rig.manager.push_token_for(ALICE), None);
    assert!(rig.tokens.token_for(ALICE).is_some(), "the token is kept so a later session can forget it");
}

#[test]
fn coming_back_after_a_long_absence_makes_the_phone_pushable_again() {
    let mut rig = rig();
    left_with_a_token_and_a_prompt_waiting(&mut rig);
    rig.clock.advance(3.0 * DAY_SECONDS);
    assert!(rig.manager.connected(ALICE));
    assert_eq!(rig.manager.push_tokens(), ["beef"]);
    rig.clock.advance(3.0 * DAY_SECONDS);
    assert_eq!(rig.manager.push_token_for(ALICE).as_deref(), Some("beef"), "still connected");
    assert!(rig.manager.disconnect(ALICE));
    rig.clock.advance(DAY_SECONDS + 1.0);
    assert_eq!(rig.manager.push_token_for(ALICE), None);
}
