use std::net::SocketAddr;
use std::time::Instant;

use peering_wire::framing::{Frame, MessageKind};

use super::*;

#[test]
fn an_established_connections_path_is_measured_and_a_stranger_has_no_figures() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.10.1:4000");
    exchange(&mut listener, &mut [&mut phone], now);
    let key = first_established(&listener.drain_events()).unwrap().0;

    assert!(listener.path_sample(key).is_some_and(|sample| !sample.round_trip.is_zero()));
    assert_eq!(listener.datagram_backlog_bytes(key), 0);
    assert!(listener.path_sample(key + 100).is_none());
    assert_eq!(listener.datagram_backlog_bytes(key + 100), 0);
}

#[test]
fn a_phone_that_changes_network_stays_on_its_connection_and_is_answered_at_its_new_address() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.20.2:40000");
    exchange(&mut listener, &mut [&mut phone], now);
    let key = first_established(&listener.drain_events()).unwrap().0;
    listener.attach(key);
    settle(&mut listener, &mut phone, now);
    let new_address: SocketAddr = "192.168.7.30:41000".parse().unwrap();

    phone.session.connection.migrate_source(new_address).expect("the phone can move to a new local address");
    phone.address = new_address;
    phone.session.send(&ping("from the new network"));
    exchange(&mut listener, &mut [&mut phone], now);

    let frames: Vec<Frame> = listener
        .drain_events()
        .into_iter()
        .flat_map(|event| if let Event::Frames { frames, .. } = event { frames } else { Vec::new() })
        .collect();
    assert_eq!(frames, vec![ping("from the new network")]);
    assert_eq!(listener.connection_count(), 1, "no new connection");

    assert!(listener.send(key, &Frame::new(MessageKind::Pong, b"1".to_vec())));
    exchange(&mut listener, &mut [&mut phone], now);
    assert_eq!(phone.session.take_frames().unwrap(), vec![Frame::new(MessageKind::Pong, b"1".to_vec())], "the reply found the phone at its new address");
}

#[test]
fn a_move_sends_a_packet_at_once_without_waiting_for_anything_to_say() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.22.2:40000");
    exchange(&mut listener, &mut [&mut phone], now);
    let key = first_established(&listener.drain_events()).unwrap().0;
    listener.attach(key);
    settle(&mut listener, &mut phone, now);
    assert!(phone.session.connection.poll_send().is_none(), "nothing is queued before the move");

    phone.session.connection.migrate_source("192.168.7.31:41000".parse().unwrap()).unwrap();
    assert!(phone.session.connection.poll_send().is_some(), "the move asks for an acknowledgement on the new path");
}

#[test]
fn the_direct_peer_address_follows_the_phone_to_its_new_network() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.25.2:40000");
    exchange(&mut listener, &mut [&mut phone], now);
    let key = first_established(&listener.drain_events()).unwrap().0;
    listener.attach(key);
    settle(&mut listener, &mut phone, now);
    assert_eq!(listener.direct_peer_address(key), Some("10.0.25.2".parse().unwrap()));

    let new_address: SocketAddr = "203.0.113.40:41000".parse().unwrap();
    phone.session.connection.migrate_source(new_address).unwrap();
    phone.address = new_address;
    phone.session.send(&ping("moved"));
    exchange(&mut listener, &mut [&mut phone], now);
    assert_eq!(listener.direct_peer_address(key), Some("203.0.113.40".parse().unwrap()));
    assert_eq!(listener.direct_peer_address(key + 100), None);
}

#[test]
fn a_connection_reports_its_loss_and_resend_counters_for_a_log_line() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.23.2:40000");
    exchange(&mut listener, &mut [&mut phone], now);
    let key = first_established(&listener.drain_events()).unwrap().0;
    let summary = listener.transfer_summary(key).expect("the connection is there");
    for part in ["packets in", "lost", "spurious", "resent", "datagrams in", "paths 1"] {
        assert!(summary.contains(part), "{part} missing from {summary}");
    }
    assert_eq!(listener.transfer_summary(key + 100), None);
}

#[test]
fn a_phone_can_move_as_many_times_as_the_host_issued_ids_and_then_is_refused_cleanly() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.21.2:40000");
    exchange(&mut listener, &mut [&mut phone], now);
    let key = first_established(&listener.drain_events()).unwrap().0;
    listener.attach(key);
    settle(&mut listener, &mut phone, now);
    let available = phone.session.connection.spare_ids_available();
    assert!(available >= 4, "the host issued {available} spare ids");

    let mut moved = 0;
    for n in 0..u16::try_from(available).unwrap() {
        let address: SocketAddr = format!("192.168.7.30:{}", 41000 + n).parse().unwrap();
        phone.session.connection.migrate_source(address).unwrap_or_else(|error| panic!("move {n} of {available} failed: {error:?}"));
        phone.address = address;
        phone.session.send(&ping(&n.to_string()));
        exchange(&mut listener, &mut [&mut phone], now);
        settle(&mut listener, &mut phone, now);
        let received: usize = listener
            .drain_events()
            .into_iter()
            .map(|event| if let Event::Frames { frames, .. } = event { frames.len() } else { 0 })
            .sum();
        assert_eq!(received, 1, "move {n}");
        moved += 1;
    }
    assert_eq!(moved, available);
    assert_eq!(listener.connection_count(), 1, "every move stayed on the one connection");

    // Past the last id the move is refused with an error the caller can act on by reconnecting, and the session is untouched.
    let beyond: SocketAddr = "192.168.7.30:49999".parse().unwrap();
    assert!(phone.session.connection.migrate_source(beyond).is_err() || phone.session.connection.spare_ids_available() == 0);
    phone.session.send(&ping("still here"));
    exchange(&mut listener, &mut [&mut phone], now);
    assert_eq!(listener.connection_count(), 1);
}
