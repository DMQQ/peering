//! The program in front on the PC, sent to a phone that said it follows it: on connecting, and when it changes. Never to a phone
//! that did not say so, and never for the host's own window.

mod support;

use std::sync::Arc;

use peering_core::fakes::foreground::ScriptedForeground;
use peering_core::ports::foreground::ForegroundWindow;
use peering_host::runtime::HostExtras;
use peering_wire::file_offer::FrontmostApp;
use peering_wire::framing::{Frame, MessageKind};
use peering_wire::handshake::ClientHello;
use support::*;

fn window(application: &str, program: &str, title: &str) -> ForegroundWindow {
    ForegroundWindow { application: application.to_owned(), program: program.to_owned(), title: title.to_owned(), own_program: false }
}

fn harness_following(foreground: &ScriptedForeground) -> Harness {
    harness_with_extras(HostExtras { foreground: Arc::new(foreground.clone()), ..Default::default() })
}

fn following_hello(follows: Option<bool>) -> Frame {
    let hello = ClientHello {
        client_id: CLIENT_ID.to_owned(),
        client_name: CLIENT_NAME.to_owned(),
        protocol_version: peering_core::session::handshake::PROTOCOL_VERSION,
        wants_pairing: true,
        supports_frontmost_app: follows,
        ..ClientHello::default()
    };
    encode_json(MessageKind::ClientHello, &hello)
}

async fn reconnect(harness: &Harness, follows: Option<bool>) -> Phone {
    let mut phone = Phone::connect(&harness.runtime, direct_peer());
    phone.send(role_frame(CONTROL_ROLE)).await;
    phone.send(following_hello(follows)).await;
    phone
}

#[test]
fn a_phone_that_follows_is_sent_the_program_in_front_and_each_change() {
    run(async {
        let foreground = ScriptedForeground::default();
        let harness = harness_following(&foreground);
        drop(paired_phone(&harness.runtime).await);
        let mut phone = reconnect(&harness, Some(true)).await;
        phone.next_of(MessageKind::Catalog).await;

        foreground.show(Some(window("Notepad", "notepad.exe", "notes.txt - Notepad")));
        harness.runtime.pump_frontmost();
        let first: FrontmostApp = decode_json(&phone.next_of(MessageKind::FrontmostApp).await);
        assert_eq!(first.name.as_deref(), Some("Notepad"));
        assert_eq!(first.bundle_identifier.as_deref(), Some("notepad.exe"));
        assert_eq!(first.window_title.as_deref(), Some("notes.txt - Notepad"));

        foreground.show(Some(window("Chrome", "chrome.exe", "")));
        harness.runtime.pump_frontmost();
        let second: FrontmostApp = decode_json(&phone.next_of(MessageKind::FrontmostApp).await);
        assert_eq!(second.bundle_identifier.as_deref(), Some("chrome.exe"));
    });
}

#[test]
fn a_program_that_stays_in_front_is_sent_once() {
    run(async {
        let foreground = ScriptedForeground::default();
        let harness = harness_following(&foreground);
        drop(paired_phone(&harness.runtime).await);
        let mut phone = reconnect(&harness, Some(true)).await;
        phone.next_of(MessageKind::Catalog).await;

        foreground.show(Some(window("Notepad", "notepad.exe", "")));
        for _ in 0..3 {
            harness.runtime.pump_frontmost();
        }
        phone.next_of(MessageKind::FrontmostApp).await;
        phone.send(Frame::empty(MessageKind::Ping)).await;
        loop {
            let frame = phone.next().await;
            assert_ne!(frame.kind, MessageKind::FrontmostApp, "an unchanged program is not repeated");
            if frame.kind == MessageKind::Pong {
                break;
            }
        }
    });
}

#[test]
fn a_phone_that_connects_later_is_told_what_is_in_front_at_once() {
    run(async {
        let foreground = ScriptedForeground::default();
        let harness = harness_following(&foreground);
        drop(paired_phone(&harness.runtime).await);
        let mut first = reconnect(&harness, Some(true)).await;
        first.next_of(MessageKind::Catalog).await;
        foreground.show(Some(window("Notepad", "notepad.exe", "")));
        harness.runtime.pump_frontmost();
        first.next_of(MessageKind::FrontmostApp).await;

        let mut second = reconnect(&harness, Some(true)).await;
        let told: FrontmostApp = decode_json(&second.next_of(MessageKind::FrontmostApp).await);
        assert_eq!(told.bundle_identifier.as_deref(), Some("notepad.exe"));
    });
}

#[test]
fn a_phone_that_did_not_say_it_follows_is_never_sent_one() {
    run(async {
        let foreground = ScriptedForeground::default();
        let harness = harness_following(&foreground);
        drop(paired_phone(&harness.runtime).await);
        for follows in [None, Some(false)] {
            let mut phone = reconnect(&harness, follows).await;
            phone.next_of(MessageKind::Catalog).await;
            foreground.show(Some(window("Notepad", "notepad.exe", "")));
            harness.runtime.pump_frontmost();
            assert!(!phone.sync_seeing(MessageKind::FrontmostApp).await, "follows: {follows:?}");
        }
    });
}

#[test]
fn the_hosts_own_window_in_front_is_not_sent() {
    run(async {
        let foreground = ScriptedForeground::default();
        let harness = harness_following(&foreground);
        drop(paired_phone(&harness.runtime).await);
        let mut phone = reconnect(&harness, Some(true)).await;
        phone.next_of(MessageKind::Catalog).await;

        foreground.show(Some(ForegroundWindow { own_program: true, ..window("Peering", "peering-host.exe", "Peering") }));
        harness.runtime.pump_frontmost();
        assert!(!phone.sync_seeing(MessageKind::FrontmostApp).await);
    });
}

#[test]
fn a_host_that_cannot_read_the_foreground_sends_nothing() {
    run(async {
        let harness = harness();
        drop(paired_phone(&harness.runtime).await);
        let mut phone = reconnect(&harness, Some(true)).await;
        phone.next_of(MessageKind::Catalog).await;
        harness.runtime.pump_frontmost();
        assert!(!phone.sync_seeing(MessageKind::FrontmostApp).await);
    });
}
