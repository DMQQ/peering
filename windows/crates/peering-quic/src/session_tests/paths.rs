use std::net::SocketAddr;

use peering_wire::framing::{Frame, MessageKind};

use super::*;

#[test]
fn the_sender_measures_the_paths_bandwidth_as_the_bandwidth_based_controller_does() {
    let mut pair = Pair::established();
    let burst = Frame::new(MessageKind::TerminalEvent, vec![7; 48 * 1024]);
    for _ in 0..16 {
        pair.server.send(&burst);
    }
    pair.pump();
    assert_eq!(pair.client.take_frames().unwrap().len(), 16);
    assert!(pair.server.connection.path_sample().unwrap().bandwidth_bytes_per_second > 0);
}

#[test]
fn the_path_a_handshake_used_is_already_validated_and_an_unknown_address_is_not() {
    let pair = Pair::established();
    let local: SocketAddr = CLIENT.parse().unwrap();
    let peer: SocketAddr = SERVER.parse().unwrap();
    assert!(pair.client.connection.is_path_validated(local, peer));
    let elsewhere: SocketAddr = "203.0.113.7:50000".parse().unwrap();
    assert!(!pair.client.connection.is_path_validated(local, elsewhere));
}

#[test]
fn once_established_each_end_gives_the_other_spare_connection_ids_to_move_with() {
    let mut pair = Pair::established();
    assert_eq!(pair.client.connection.spare_ids_available(), 0, "none before the ends have looked at what arrived");

    pair.client.take_frames().unwrap();
    pair.server.take_frames().unwrap();
    pair.pump();
    pair.client.take_frames().unwrap();
    pair.server.take_frames().unwrap();

    assert!(pair.client.connection.spare_ids_available() > 0);
    assert!(pair.server.connection.spare_ids_available() > 0);
}

#[test]
fn a_measured_path_reports_its_round_trip_capacity_and_the_datagrams_still_queued() {
    let mut pair = Pair::established();
    assert_eq!(pair.server.connection.path_sample().map(|sample| sample.round_trip.is_zero()), Some(false));

    pair.server.send(&Frame::new(MessageKind::VideoFrame, vec![3; 200_000]));
    assert!(pair.server.connection.datagram_backlog_bytes() > 0, "queued before any packet has gone out");
    pair.pump();

    let sample = pair.server.connection.path_sample().expect("the path was measured");
    assert!(sample.minimum_round_trip <= sample.round_trip);
    assert!(sample.sent_bytes > 100_000, "sent {}", sample.sent_bytes);
    assert!(sample.congestion_window_bytes > 0);
}

#[test]
fn a_path_sample_is_none_for_a_connection_that_has_not_sent_anything() {
    let client_material = make("phone");
    let mut config = identity(&client_material).quic_config().unwrap();
    let connection = Connection::connect(CLIENT.parse().unwrap(), SERVER.parse().unwrap(), &mut config).unwrap();
    assert_eq!(connection.path_sample().map(|sample| sample.sent_bytes), Some(0));
}
