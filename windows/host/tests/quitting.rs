mod support;

use std::time::Duration;

use peering_wire::command::{Modifiers, RemoteCommand};
use peering_wire::framing::MessageKind;
use support::quic::*;
use support::*;

fn releases(harness: &Harness) -> usize {
    let input = harness.input.lock().expect("the input is not poisoned");
    input.applied().iter().filter(|(command, _)| matches!(command, RemoteCommand::KeyUp { key_code: 0x10, .. })).count()
}

#[test]
fn quitting_lifts_a_held_key_and_closes_the_phones_connection_without_telling_it_to_stay_away() {
    run(async {
        let (harness, mut phone) = paired_quic_phone().await;
        for frame in hello_frames() {
            phone.session.send(&frame);
        }
        let key_down = RemoteCommand::KeyDown { key_code: 0x10, modifiers: Modifiers::NONE };
        phone.session.send(&encode_json(MessageKind::Command, &key_down));
        phone.flush();
        phone.run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::Catalog)).await;
        until_async(|| !harness.input.lock().expect("the input is not poisoned").applied().is_empty()).await;
        assert_eq!(releases(&harness), 0);

        let handle = harness.runtime.handle();
        let quitting = std::thread::spawn(move || handle.end_sessions_for_quit(Duration::from_secs(30)));
        let last = phone.run_until(|session, _| session.connection.is_ended()).await;

        assert_eq!(releases(&harness), 1);
        // Not the close a connection gives itself a second later, on finding its session gone: the process has exited by then.
        assert_eq!(phone.session.connection.close_reason().as_deref(), Some("listener stopped"));
        assert!(!last.iter().any(|frame| frame.kind == MessageKind::Error));
        until_async(|| quitting.is_finished()).await;
    });
}

#[test]
fn quitting_does_not_wait_longer_than_its_limit_for_a_stuck_host() {
    let harness = harness();
    let started = std::time::Instant::now();
    harness.runtime.handle().end_sessions_for_quit(Duration::from_millis(50));
    assert!(started.elapsed() >= Duration::from_millis(50), "nobody serves the request here");
    assert!(started.elapsed() < Duration::from_secs(5));
}

/// Waits for something real sockets and threads bring about, which `until` would give up on too soon.
async fn until_async(mut holds: impl FnMut() -> bool) {
    tokio::time::timeout(Duration::from_secs(5), async {
        while !holds() {
            tokio::time::sleep(Duration::from_millis(5)).await;
        }
    })
    .await
    .expect("in time");
}
