mod support;

use std::net::SocketAddr;

use peering_core::fakes::secret_store::InMemorySecretStore;
use peering_net::identity::HostIdentity;
use peering_net::quic::testing::{phone_identity, FakeRelay, Phone};
use peering_net::quic::QuicHostListener;
use peering_quic::listener::{Limits, RelayRoute};
use peering_core::ports::capture::RawFrame;
use peering_core::ports::clock::Clock;
use peering_wire::framing::{Frame, MessageKind};
use peering_wire::video::EncodedVideoFrame;
use support::*;
use tokio::task::spawn_local;

const LOOPBACK: &str = "127.0.0.1:0";

/// Two private addresses the PC pretends to have, announced to a phone that is authorised.
fn lan_addresses() -> peering_host::runtime::LanAddresses {
    std::sync::Arc::new(|| vec!["192.168.1.20".parse().expect("an address"), "10.0.0.4".parse().expect("an address")])
}

/// Starts the host's QUIC serving over `harness` on a loopback port and dials it with a phone that has finished its handshake.
async fn dialled_phone(harness: &Harness) -> Phone {
    let identity = HostIdentity::load(&InMemorySecretStore::default(), "Studio PC").expect("an identity is made");
    let address: SocketAddr = LOOPBACK.parse().expect("an address");
    let listener = QuicHostListener::bind(&identity, address, Limits::default()).await.expect("the port binds");
    let host = listener.local_addr();
    let runtime = harness.runtime.clone();
    spawn_local(async move { runtime.serve_quic(listener, lan_addresses()).await });
    let mut phone = Phone::dial(host).await;
    phone.run_until(|session, _| session.connection.is_established()).await;
    phone
}

fn hello_frames() -> [Frame; 2] {
    [role_frame(CONTROL_ROLE), hello()]
}

#[test]
fn a_phone_over_quic_is_greeted_and_offered_a_pairing_commitment() {
    run(async {
        let harness = harness();
        let mut phone = dialled_phone(&harness).await;
        for frame in hello_frames() {
            phone.session.send(&frame);
        }
        phone.flush();

        let frames = phone
            .run_until(|_, received| {
                received.iter().any(|frame| frame.kind == MessageKind::ServerHello) && received.iter().any(|frame| frame.kind == MessageKind::PairCommit)
            })
            .await;

        let greeting = server_hello(frames.iter().find(|frame| frame.kind == MessageKind::ServerHello).expect("a hello"));
        assert!(!greeting.already_paired);
        assert_eq!(greeting.host_platform.as_deref(), Some("windows"));
    });
}

#[test]
fn a_second_phone_over_quic_hears_why_it_is_turned_away_before_the_connection_closes() {
    run(async {
        let harness = harness();
        let _first = paired_phone(&harness.runtime).await;
        let mut second = dialled_phone(&harness).await;
        second.session.send(&role_frame(CONTROL_ROLE));
        second.session.send(&hello_from("99999999-2222-3333-4444-555555555555"));
        second.flush();
        let frames = second.run_until(|session, _| session.connection.is_ended()).await;
        let refusal = frames.iter().find(|frame| frame.kind == MessageKind::Error).expect("the reason");
        assert_eq!(decode_json::<peering_wire::handshake::ErrorPayload>(refusal).code, "anotherDevice");
    });
}

#[test]
fn a_direct_probe_beside_a_live_connection_is_echoed() {
    run(async {
        let harness = harness();
        let mut phone = dialled_phone(&harness).await;
        let probe = tokio::net::UdpSocket::bind(LOOPBACK).await.expect("a socket");
        probe.send_to(&[0x00, 0x50, 0x51, 0x01, 8, 7, 6, 5, 4, 3, 2, 1], phone.host()).await.expect("sent");
        let mut answer = [0u8; 64];
        let (length, from) = tokio::time::timeout(std::time::Duration::from_secs(5), probe.recv_from(&mut answer)).await.expect("in time").expect("an answer");
        assert_eq!(from, phone.host());
        assert_eq!(answer[..length], [0x00, 0x50, 0x51, 0x02, 8, 7, 6, 5, 4, 3, 2, 1]);
        for frame in hello_frames() {
            phone.session.send(&frame);
        }
        phone.flush();
        phone.run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::ServerHello)).await;
    });
}

#[test]
fn a_ping_on_the_pulse_stream_before_authorisation_does_not_end_the_connection() {
    run(async {
        let harness = harness();
        let mut phone = dialled_phone(&harness).await;
        for frame in hello_frames() {
            phone.session.send(&frame);
        }
        phone.flush();
        phone.run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::ServerHello)).await;

        phone.session.send(&Frame::new(MessageKind::Ping, b"1".to_vec()));
        phone.flush();
        phone.run_until(|session, _| !session.connection.is_ended()).await;
    });
}

#[test]
fn a_goodbye_from_the_phone_ends_the_hosts_session_at_once() {
    run(async {
        let harness = harness();
        let mut phone = dialled_phone(&harness).await;
        for frame in hello_frames() {
            phone.session.send(&frame);
        }
        phone.flush();
        phone.run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::ServerHello)).await;

        phone.session.send(&Frame::empty(MessageKind::Goodbye));
        phone.flush();

        phone.run_until(|session, _| session.connection.is_ended()).await;
    });
}

#[test]
fn a_phone_that_sends_nothing_valid_is_not_given_a_session() {
    run(async {
        let harness = harness();
        let mut phone = dialled_phone(&harness).await;
        // A kind the host never accepts before a hello ends the connection.
        phone.session.send(&Frame::new(MessageKind::Command, b"{}".to_vec()));
        phone.flush();

        phone.run_until(|session, _| session.connection.is_ended()).await;
    });
}

/// Pairs as far as the host showing its offer, over `phone`, and says whether the host called the connection relayed.
async fn offer_is_relayed(harness: &Harness, mut phone: Phone) -> bool {
    let mut client = PairingClient::new();
    for frame in hello_frames() {
        phone.session.send(&frame);
    }
    phone.flush();
    let frames = phone.run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::PairCommit)).await;
    client.take_host_commit(frames.iter().find(|frame| frame.kind == MessageKind::PairCommit).expect("a commitment"));
    phone.session.send(&client.commit());
    phone.flush();
    let frames = phone.run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::PairReveal)).await;
    assert!(frames.iter().any(|frame| frame.kind == MessageKind::PairReveal));
    phone.session.send(&client.reveal());
    phone.flush();
    wait_for_offer(&harness.runtime).await.via_relay
}

#[test]
fn a_phone_on_the_lan_over_quic_is_not_offered_as_relayed() {
    run(async {
        let harness = harness();
        let phone = dialled_phone(&harness).await;
        assert!(!offer_is_relayed(&harness, phone).await);
    });
}

#[test]
fn a_phone_through_a_relay_allocation_is_served_and_offered_as_relayed() {
    run(async {
        let harness = harness();
        let identity = HostIdentity::load(&InMemorySecretStore::default(), "Studio PC").expect("an identity is made");
        let listener = QuicHostListener::bind(&identity, LOOPBACK.parse().expect("an address"), Limits::default()).await.expect("the port binds");
        let relay = FakeRelay::start([0x11; 16], [0x22; 16]).await;
        listener.attach_relay(RelayRoute { address: relay.address, token: [0x11; 16] });
        let runtime = harness.runtime.clone();
        spawn_local(async move { runtime.serve_quic(listener, lan_addresses()).await });
        let mut phone = Phone::dial_via_relay(relay.address, [0x22; 16]).await;
        phone.run_until(|session, _| session.connection.is_established()).await;

        assert!(offer_is_relayed(&harness, phone).await);
    });
}

/// A host that already paired with the phone owning `phone`, serving QUIC on a loopback port, and that phone dialled in.
async fn paired_quic_phone() -> (Harness, Phone) {
    let phone = phone_identity();
    let list = format!(
        r#"[{{"id":"{CLIENT_ID}","name":"{CLIENT_NAME}","public_key":"{}","last_seen_unix":1}}]"#,
        hex::encode(phone.public_key_bytes())
    );
    let harness = harness_with_stored_secret("pairedDevices", list.as_bytes());
    let identity = HostIdentity::load(&InMemorySecretStore::default(), "Studio PC").expect("an identity is made");
    let listener = QuicHostListener::bind(&identity, LOOPBACK.parse().expect("an address"), Limits::default()).await.expect("the port binds");
    let host = listener.local_addr();
    let runtime = harness.runtime.clone();
    spawn_local(async move { runtime.serve_quic(listener, lan_addresses()).await });
    let mut dialled = Phone::dial_with(host, &phone).await;
    dialled.run_until(|session, _| session.connection.is_established()).await;
    (harness, dialled)
}

#[test]
fn a_paired_phone_over_quic_is_recognised_by_its_certificate_key_alone() {
    run(async {
        let (_harness, mut phone) = paired_quic_phone().await;
        for frame in hello_frames() {
            phone.session.send(&frame);
        }
        phone.flush();

        let frames = phone.run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::Catalog)).await;

        let greeting = server_hello(frames.iter().find(|frame| frame.kind == MessageKind::ServerHello).expect("a hello"));
        assert!(greeting.already_paired, "the pin matched the key the QUIC handshake showed");
    });
}

#[test]
fn pictures_reach_a_quic_phone_on_its_one_connection_as_datagrams() {
    run(async {
        let (harness, mut phone) = paired_quic_phone().await;
        for frame in hello_frames() {
            phone.session.send(&frame);
        }
        phone.session.send(&encode_json(MessageKind::Command, &select_display_command()));
        phone.flush();
        phone.run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::Catalog)).await;
        // The command was written behind the hello; a ping that has come back means the host acted on it.
        phone.session.send(&Frame::empty(MessageKind::Ping));
        phone.flush();
        phone.run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::Pong)).await;

        harness.capture.lock().expect("the capture is not poisoned").push_frame(RawFrame { width: 1920, height: 1080, sequence: 1 });
        harness.runtime.pump_video(harness.clock.now_seconds()).expect("the pump runs");

        let frames = phone
            .run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::VideoConfig) && received.iter().any(|frame| frame.kind == MessageKind::VideoFrame))
            .await;
        let picture = frames.iter().find(|frame| frame.kind == MessageKind::VideoFrame).expect("a picture");
        assert!(EncodedVideoFrame::decode(&picture.payload).is_ok(), "the picture survived the datagram path whole");
    });
}

#[test]
fn an_authorised_phone_is_told_the_pcs_lan_addresses_and_a_stranger_is_not() {
    run(async {
        let (_harness, mut phone) = paired_quic_phone().await;
        for frame in hello_frames() {
            phone.session.send(&frame);
        }
        phone.flush();

        let frames = phone.run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::DirectCandidates)).await;

        let announced = frames.iter().find(|frame| frame.kind == MessageKind::DirectCandidates).expect("an announcement");
        let candidates: peering_wire::direct_candidates::DirectCandidates = decode_json(announced);
        assert_eq!(candidates.addresses.len(), 2);
        assert!(candidates.addresses[0].starts_with("192.168.1.20:") && candidates.addresses[1].starts_with("10.0.0.4:"));
        assert!(candidates.addresses.iter().all(|address| peering_wire::direct_candidates::parse(address).is_some()));
    });
}

#[test]
fn a_phone_that_has_not_been_authorised_is_told_nothing_about_the_network() {
    run(async {
        let harness = harness();
        let mut phone = dialled_phone(&harness).await;
        let mut client = PairingClient::new();
        for frame in hello_frames() {
            phone.session.send(&frame);
        }
        phone.flush();
        let frames = phone.run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::PairCommit)).await;
        client.take_host_commit(frames.iter().find(|frame| frame.kind == MessageKind::PairCommit).expect("a commitment"));
        phone.session.send(&client.commit());
        phone.flush();
        phone.run_until(|_, received| received.iter().any(|frame| frame.kind == MessageKind::PairReveal)).await;
        phone.session.send(&client.reveal());
        phone.flush();
        // The host now shows its pairing offer and waits for the owner: it has said everything it will to a stranger.
        wait_for_offer(&harness.runtime).await;
        // A few turns of the phone's loop, enough for anything the host had queued to arrive.
        let mut turns = 0;
        let frames = phone
            .run_until(|_, _| {
                turns += 1;
                turns > 8
            })
            .await;

        assert!(frames.iter().all(|frame| frame.kind != MessageKind::DirectCandidates), "{:?}", frames.iter().map(|frame| frame.kind).collect::<Vec<_>>());
    });
}
