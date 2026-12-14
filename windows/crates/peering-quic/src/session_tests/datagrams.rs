use peering_wire::framing::{Frame, MessageKind};

use super::*;

#[test]
fn a_picture_larger_than_a_datagram_arrives_whole_by_chunks() {
    let mut pair = Pair::established();
    let picture = Frame::new(MessageKind::VideoFrame, (0..20_000u32).map(|n| (n % 251) as u8).collect());
    assert!(pair.server.send(&picture));
    pair.pump();
    assert_eq!(pair.client.take_frames().unwrap(), vec![picture]);
}

#[test]
fn every_packet_of_a_large_picture_fits_the_smallest_path_and_the_picture_arrives_whole() {
    let mut pair = Pair::established();
    let picture = Frame::new(MessageKind::VideoFrame, (0..60_000u32).map(|n| (n * 13) as u8).collect());
    pair.server.send(&picture);

    let mut largest = 0;
    for _ in 0..10_000 {
        pair.server.write_unsent();
        let mut moved = false;
        while let Some(packet) = pair.server.connection.poll_send() {
            moved = true;
            largest = largest.max(packet.bytes.len());
            Pair::deliver(&mut pair.client, packet);
        }
        while let Some(packet) = pair.client.connection.poll_send() {
            moved = true;
            Pair::deliver(&mut pair.server, packet);
        }
        if !moved {
            break;
        }
    }
    assert_eq!(pair.client.take_frames().unwrap(), vec![picture]);
    assert!(largest <= crate::config::MAX_UDP_PAYLOAD && largest <= 1200, "a packet of {largest} bytes");
    assert!(largest > 1_000, "the picture went as packets too small to tell anything: {largest}");
}

#[test]
fn a_small_sound_frame_goes_as_one_datagram() {
    let mut pair = Pair::established();
    let sound = Frame::new(MessageKind::AudioFrame, vec![7; 300]);
    assert!(pair.server.send(&sound));
    pair.pump();
    assert_eq!(pair.client.take_frames().unwrap(), vec![sound]);
}

#[test]
fn a_stranger_cannot_have_the_host_assemble_a_large_picture_from_datagram_chunks() {
    let mut pair = Pair::established();
    pair.server.set_frame_limit(peering_wire::framing::UNPROVEN_PEER_FRAME_LIMIT);
    let big = Frame::new(MessageKind::VideoFrame, vec![5; 200_000]);
    assert!(pair.client.send(&big));
    pair.pump();
    assert!(pair.server.take_frames().map_or(true, |frames| frames.is_empty()), "an unproven peer's 200 KB frame was assembled");

    pair.server.set_frame_limit(peering_wire::framing::MAX_FRAME_LENGTH);
    assert!(pair.client.send(&big));
    pair.pump();
    assert_eq!(pair.server.take_frames().unwrap(), vec![big]);
}

#[test]
fn a_path_ping_and_its_pong_cross_as_datagrams_and_no_stream_opens_for_them() {
    let mut pair = Pair::established();
    let ping = Frame::new(MessageKind::PathPing, br#"{"sequence":1}"#.to_vec());
    let pong = Frame::new(MessageKind::PathPong, br#"{"sequence":1}"#.to_vec());
    assert!(pair.client.send(&ping));
    pair.pump();
    assert_eq!(pair.server.take_frames().unwrap(), vec![ping]);
    assert!(pair.server.send(&pong));
    pair.pump();
    assert_eq!(pair.client.take_frames().unwrap(), vec![pong]);
    assert!(pair.client.connection.transfer_summary().contains("datagrams in 1, out 1"), "{}", pair.client.connection.transfer_summary());
}

#[test]
fn one_lost_packet_of_a_picture_is_repaired_by_parity() {
    let mut pair = Pair::established();
    pair.server.parity_group = 4;
    let picture = Frame::new(MessageKind::VideoFrame, (0..12_000u32).map(|n| (n % 241) as u8).collect());
    pair.server.send(&picture);

    let mut lost = 0;
    pair.pump_with(|from_client, index| {
        let drop = !from_client && index == 3;
        lost += usize::from(drop);
        drop
    });
    assert_eq!(lost, 1);
    assert_eq!(pair.client.take_frames().unwrap(), vec![picture]);
}
