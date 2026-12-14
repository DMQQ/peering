use std::time::Instant;

use peering_wire::framing::{Frame, MessageKind};

use super::*;
use crate::stream_class::StreamClass;

/// A short-header packet carrying `id`, which anyone on the path can write and quiche cannot decrypt.
fn forged_short_header(id: &[u8]) -> Vec<u8> {
    let mut packet = vec![0x40];
    packet.extend_from_slice(id);
    packet.extend_from_slice(&[0x5a; 40]);
    packet
}

#[test]
fn a_forged_packet_with_a_real_id_through_a_relay_port_adopts_nothing() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.0.2:40000");
    exchange(&mut listener, &mut [&mut phone], now);
    let key = first_established(&listener.drain_events()).unwrap().0;
    let port = listener.attach_relay(route(), now);
    binds(&mut listener);
    listener.drain_events();

    let real_id = listener.entries[&key].session.connection.source_id();
    listener.receive(&mut forged_short_header(&real_id), RELAY.parse().unwrap(), Some(port), now);

    assert!(listener.drain_events().iter().all(|event| !matches!(event, Event::RelayAdopted { .. })));
    assert!(listener.entries[&key].reply_via.is_empty(), "no reply route was learned from a packet nobody could read");
    assert!(listener.ports[&port].owner.is_none());
}

#[test]
fn a_packet_quiche_does_not_take_on_a_live_connection_still_lets_it_be_served() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.24.2:40000");
    exchange(&mut listener, &mut [&mut phone], now);
    let key = first_established(&listener.drain_events()).unwrap().0;
    listener.attach(key);
    settle(&mut listener, &mut phone, now);
    listener.drain_events();

    phone.session.send(&ping("waiting to be read"));
    let mut carried = phone.session.connection.poll_send().expect("the ping goes out").bytes;
    let entry = listener.entries.get_mut(&key).unwrap();
    entry.session.connection.receive(&mut carried, phone.address, SERVER.parse().unwrap()).unwrap();
    let real_id = entry.session.connection.source_id();

    // quiche drops nearly every malformed packet on an established connection without an error, so this is Unread; an error
    // (Refused) takes the same path, but no packet reachable from outside the connection's keys produces one to test with.
    let mut unread = vec![0xc0, 0xde, 0xad, 0xbe, 0xef, CONNECTION_ID_LENGTH as u8];
    unread.extend_from_slice(&real_id);
    unread.extend_from_slice(&[0, 0, 0, 5, 1, 2, 3, 4, 5]);
    listener.receive(&mut unread, phone.address, None, now);

    let frames: Vec<Frame> = listener
        .drain_events()
        .into_iter()
        .flat_map(|event| if let Event::Frames { frames, .. } = event { frames } else { Vec::new() })
        .collect();
    assert_eq!(frames, vec![ping("waiting to be read")], "the connection was served after a packet quiche refused");
    assert_eq!(listener.connection_count(), 1);
}

#[test]
fn a_junk_first_packet_that_names_a_new_id_opens_no_connection() {
    let (mut listener, _) = listener_with(Limits::default());
    let from: SocketAddr = "10.0.8.1:4000".parse().unwrap();
    let mut initial_shaped = vec![0xc0, 0, 0, 0, 1, CONNECTION_ID_LENGTH as u8];
    initial_shaped.extend_from_slice(&[9u8; CONNECTION_ID_LENGTH]);
    initial_shaped.extend_from_slice(&[0, 0, 0, 5, 1, 2, 3, 4, 5]);
    listener.receive(&mut initial_shaped, from, None, Instant::now());
    assert_eq!(listener.connection_count(), 0);
}

#[test]
fn a_first_flight_sent_twice_completes_on_one_connection() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.9.1:4000");
    for _ in 0..50 {
        while let Some(mut packet) = phone.session.connection.poll_send() {
            let mut repeat = packet.bytes.clone();
            listener.receive(&mut packet.bytes, phone.address, None, now);
            listener.receive(&mut repeat, phone.address, None, now);
        }
        while let Some(mut transmit) = listener.poll_transmit() {
            let _ = phone.session.connection.receive(&mut transmit.bytes, SERVER.parse().unwrap(), phone.address);
        }
        if phone.session.connection.is_established() {
            break;
        }
    }
    exchange(&mut listener, &mut [&mut phone], now);
    assert!(phone.session.connection.is_established());
    assert_eq!(listener.connection_count(), 1);
}

fn stream_frame_header(declared: u32) -> Vec<u8> {
    let mut bytes = declared.to_be_bytes().to_vec();
    bytes.push(MessageKind::Command as u8);
    bytes
}

#[test]
fn a_peer_declaring_a_huge_frame_before_it_is_proven_is_closed_and_one_that_is_proven_may() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut stranger = client_at("10.0.10.1:4000");
    exchange(&mut listener, &mut [&mut stranger], now);
    let strangers_key = first_established(&listener.drain_events()).unwrap().0;
    listener.attach(strangers_key);
    let stream = StreamClass::Control.stream_id(true);
    stranger.session.connection.send_on_stream(stream, &stream_frame_header(8 * 1024 * 1024));
    exchange(&mut listener, &mut [&mut stranger], now);
    assert!(
        listener.drain_events().iter().any(|event| matches!(event, Event::Closed { key, .. } if *key == strangers_key)),
        "a frame of 8 MiB from a peer that proved nothing ends its connection"
    );

    let mut paired = client_at("10.0.10.2:4000");
    exchange(&mut listener, &mut [&mut paired], now);
    let paired_key = first_established(&listener.drain_events()).unwrap().0;
    listener.attach(paired_key);
    listener.lift_frame_limit(paired_key);
    paired.session.send(&Frame::new(MessageKind::Command, vec![3; 200_000]));
    exchange(&mut listener, &mut [&mut paired], now);
    let received: Vec<usize> = listener
        .drain_events()
        .into_iter()
        .flat_map(|event| if let Event::Frames { frames, .. } = event { frames } else { Vec::new() })
        .map(|frame| frame.payload.len())
        .collect();
    assert_eq!(received, vec![200_000]);
}
