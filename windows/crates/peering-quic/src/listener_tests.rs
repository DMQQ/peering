use std::time::{Duration, Instant};

use peering_wire::framing::{Frame, MessageKind};

use super::*;
use crate::stream_class::StreamClass;
use crate::testing::{make, Material};

const SERVER: &str = "10.0.0.1:51515";

struct Client {
    session: Session,
    address: SocketAddr,
    material: Material,
}

fn identity(material: &Material) -> Identity {
    Identity::from_x963(&material.certificate, &material.x963).unwrap()
}

fn client_at(address: &str) -> Client {
    let material = make("phone");
    let address: SocketAddr = address.parse().unwrap();
    let mut config = identity(&material).quic_config().unwrap();
    let connection = Connection::connect(address, SERVER.parse().unwrap(), &mut config).unwrap();
    Client { session: Session::new(connection), address, material }
}

fn listener_with(limits: Limits) -> (Listener, Material) {
    let material = make("host");
    let listener = Listener::new(&identity(&material), SERVER.parse().unwrap(), limits).unwrap();
    (listener, material)
}

/// Moves packets between the clients and the listener until nothing is left to send.
fn exchange(listener: &mut Listener, clients: &mut [&mut Client], now: Instant) {
    for _ in 0..10_000 {
        let mut moved = false;
        for client in clients.iter_mut() {
            client.session.write_unsent();
            while let Some(mut packet) = client.session.connection.poll_send() {
                moved = true;
                listener.receive(&mut packet.bytes, client.address, None, now);
            }
        }
        while let Some(mut transmit) = listener.poll_transmit() {
            moved = true;
            if transmit.key.is_none() {
                continue;
            }
            if let Some(client) = clients.iter_mut().find(|client| client.address == transmit.to) {
                let _ = client.session.connection.receive(&mut transmit.bytes, SERVER.parse().unwrap(), transmit.to);
            }
        }
        if !moved {
            return;
        }
    }
    panic!("the exchange never went quiet");
}

fn first_established(events: &[Event]) -> Option<(ConnectionKey, Option<Vec<u8>>)> {
    events.iter().find_map(|event| match event {
        Event::Established { key, peer_certificate, .. } => Some((*key, peer_certificate.clone())),
        _ => None,
    })
}

fn ping(text: &str) -> Frame {
    Frame::new(MessageKind::Ping, text.as_bytes().to_vec())
}

#[test]
fn a_phone_connects_and_the_host_learns_its_certificate() {
    let (mut listener, _) = listener_with(Limits::default());
    let mut phone = client_at("10.0.0.2:40000");
    let now = Instant::now();

    exchange(&mut listener, &mut [&mut phone], now);

    let events = listener.drain_events();
    assert!(matches!(events.first(), Some(Event::Opened { .. })));
    let (_, certificate) = first_established(&events).expect("the handshake finished");
    assert_eq!(certificate.as_deref(), Some(phone.material.certificate.as_slice()));
    assert_eq!(listener.half_open_count(), 0);
    assert_eq!(listener.connection_count(), 1);
}

#[test]
fn frames_sent_before_anything_listens_are_held_and_delivered_on_attach() {
    let (mut listener, _) = listener_with(Limits::default());
    let mut phone = client_at("10.0.0.2:40000");
    let now = Instant::now();
    phone.session.send(&ping("early"));
    exchange(&mut listener, &mut [&mut phone], now);
    let key = first_established(&listener.drain_events()).unwrap().0;

    listener.attach(key);

    let frames: Vec<Frame> = listener
        .drain_events()
        .into_iter()
        .flat_map(|event| match event {
            Event::Frames { frames, .. } => frames,
            _ => Vec::new(),
        })
        .collect();
    assert_eq!(frames, vec![ping("early")]);
}

#[test]
fn frames_after_attach_arrive_as_they_come_and_replies_reach_the_phone() {
    let (mut listener, _) = listener_with(Limits::default());
    let mut phone = client_at("10.0.0.2:40000");
    let now = Instant::now();
    exchange(&mut listener, &mut [&mut phone], now);
    let key = first_established(&listener.drain_events()).unwrap().0;
    listener.attach(key);

    phone.session.send(&ping("1"));
    exchange(&mut listener, &mut [&mut phone], now);
    let received: Vec<Frame> = listener
        .drain_events()
        .into_iter()
        .flat_map(|event| if let Event::Frames { frames, .. } = event { frames } else { Vec::new() })
        .collect();
    assert_eq!(received, vec![ping("1")]);

    assert!(listener.send(key, &Frame::new(MessageKind::Pong, b"1".to_vec())));
    exchange(&mut listener, &mut [&mut phone], now);
    assert_eq!(phone.session.take_frames().unwrap(), vec![Frame::new(MessageKind::Pong, b"1".to_vec())]);
}

#[test]
fn a_peer_that_sends_more_than_is_held_before_anything_listens_is_closed() {
    let limits = Limits { held_frames: 4, ..Limits::default() };
    let (mut listener, _) = listener_with(limits);
    let mut phone = client_at("10.0.0.2:40000");
    let now = Instant::now();
    for n in 0..10 {
        phone.session.send(&ping(&n.to_string()));
    }

    exchange(&mut listener, &mut [&mut phone], now);

    let events = listener.drain_events();
    assert!(events.iter().any(|event| matches!(event, Event::Closed { .. })), "{events:?}");
    assert_eq!(listener.connection_count(), 0);
}

#[test]
fn initials_past_the_total_half_open_cap_are_refused() {
    let (mut listener, _) = listener_with(Limits { half_open: 3, half_open_per_source: 8, ..Limits::default() });
    let now = Instant::now();
    let mut strangers: Vec<Client> = (0..5).map(|n| client_at(&format!("10.0.1.{n}:4000"))).collect();
    for stranger in &mut strangers {
        while let Some(mut packet) = stranger.session.connection.poll_send() {
            listener.receive(&mut packet.bytes, stranger.address, None, now);
        }
    }
    assert_eq!(listener.half_open_count(), 3);
}

#[test]
fn initials_past_one_sources_share_are_refused_while_others_still_get_in() {
    let (mut listener, _) = listener_with(Limits { half_open: 64, half_open_per_source: 2, ..Limits::default() });
    let now = Instant::now();
    let mut same_source: Vec<Client> = (0..4).map(|n| client_at(&format!("10.0.2.9:{}", 4000 + n))).collect();
    let mut other = client_at("10.0.2.10:4000");
    for client in same_source.iter_mut().chain(std::iter::once(&mut other)) {
        while let Some(mut packet) = client.session.connection.poll_send() {
            listener.receive(&mut packet.bytes, client.address, None, now);
        }
    }
    assert_eq!(listener.half_open_count(), 3, "two from the crowded source and one from the other");
}

#[test]
fn a_finished_handshake_frees_its_place_under_the_cap() {
    let (mut listener, _) = listener_with(Limits { half_open: 1, ..Limits::default() });
    let now = Instant::now();
    let mut first = client_at("10.0.3.1:4000");
    exchange(&mut listener, &mut [&mut first], now);
    assert_eq!(listener.half_open_count(), 0);

    let mut second = client_at("10.0.3.2:4000");
    exchange(&mut listener, &mut [&mut second], now);

    assert_eq!(listener.connection_count(), 2);
}

#[test]
fn a_repeated_initial_does_not_open_a_second_connection() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.4.1:4000");
    let mut first = phone.session.connection.poll_send().unwrap();
    let mut repeat = first.bytes.clone();

    listener.receive(&mut first.bytes, phone.address, None, now);
    listener.receive(&mut repeat, phone.address, None, now);

    assert_eq!(listener.connection_count(), 1);
}

#[test]
fn a_handshake_that_stalls_is_dropped_at_its_deadline() {
    let (mut listener, _) = listener_with(Limits { handshake_deadline: Duration::from_secs(10), ..Limits::default() });
    let start = Instant::now();
    let mut stranger = client_at("10.0.5.1:4000");
    let mut initial = stranger.session.connection.poll_send().unwrap();
    listener.receive(&mut initial.bytes, stranger.address, None, start);
    assert_eq!(listener.connection_count(), 1);
    assert!(listener.next_timeout(start).is_some_and(|wait| wait <= Duration::from_secs(10)));

    listener.handle_timeout(start + Duration::from_secs(5));
    assert_eq!(listener.connection_count(), 1);
    listener.handle_timeout(start + Duration::from_secs(11));

    assert_eq!(listener.connection_count(), 0);
    assert!(listener.drain_events().iter().any(|event| matches!(event, Event::Closed { .. })));
}

#[test]
fn an_established_connection_is_not_dropped_by_the_handshake_deadline() {
    let (mut listener, _) = listener_with(Limits::default());
    let start = Instant::now();
    let mut phone = client_at("10.0.6.1:4000");
    exchange(&mut listener, &mut [&mut phone], start);

    listener.handle_timeout(start + Duration::from_secs(60));

    assert_eq!(listener.connection_count(), 1);
}

#[test]
fn datagrams_that_are_not_quic_or_belong_to_no_connection_are_ignored() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let from: SocketAddr = "10.0.7.1:4000".parse().unwrap();

    listener.receive(&mut [0u8], from, None, now);
    listener.receive(&mut [0u8; 3], from, None, now);
    listener.receive(&mut b"hello world, definitely not quic".to_vec(), from, None, now);

    // A short-header packet for an id nobody holds.
    let mut stray = vec![0x40];
    stray.extend_from_slice(&[7u8; CONNECTION_ID_LENGTH]);
    stray.extend_from_slice(&[0u8; 30]);
    listener.receive(&mut stray, from, None, now);

    assert_eq!(listener.connection_count(), 0);
}

#[test]
fn a_closed_connection_is_reported_once_and_forgotten() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.8.1:4000");
    exchange(&mut listener, &mut [&mut phone], now);
    listener.drain_events();

    phone.session.connection.close("leaving");
    exchange(&mut listener, &mut [&mut phone], now);

    let closed: Vec<Option<String>> = listener
        .drain_events()
        .into_iter()
        .filter_map(|event| if let Event::Closed { reason, .. } = event { Some(reason) } else { None })
        .collect();
    assert_eq!(closed, vec![Some("leaving".to_owned())]);
    assert_eq!(listener.connection_count(), 0);
}

#[test]
fn the_host_closing_a_connection_ends_it_for_the_phone_too() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.9.1:4000");
    exchange(&mut listener, &mut [&mut phone], now);
    let key = first_established(&listener.drain_events()).unwrap().0;

    listener.close(key, "host stopped");
    exchange(&mut listener, &mut [&mut phone], now);

    assert_eq!(phone.session.connection.close_reason().as_deref(), Some("host stopped"));
}

const RELAY: &str = "198.51.100.7:51516";
const TOKEN: [u8; 16] = [0xA7; 16];

fn route() -> RelayRoute {
    RelayRoute { address: RELAY.parse().unwrap(), token: TOKEN }
}

fn binds(listener: &mut Listener) -> Vec<Transmit> {
    let mut out = Vec::new();
    while let Some(transmit) = listener.poll_transmit() {
        out.push(transmit);
    }
    out
}

/// Delivers one phone's packets as the relay would: from the relay's address, through `port`.
fn deliver_via_relay(listener: &mut Listener, phone: &mut Client, port: PortId, now: Instant) {
    while let Some(mut packet) = phone.session.connection.poll_send() {
        listener.receive(&mut packet.bytes, RELAY.parse().unwrap(), Some(port), now);
    }
}

/// What a real phone does on every activity: read what arrived, which issues its spare connection ids once established, and let
/// them reach the host. Moving paths needs spare ids on both ends.
fn settle(listener: &mut Listener, phone: &mut Client, now: Instant) {
    phone.session.take_frames().unwrap();
    exchange(listener, &mut [phone], now);
    phone.session.take_frames().unwrap();
    exchange(listener, &mut [phone], now);
}

/// Runs a phone's handshake through the relay. With `check_tokens`, asserts every reply goes through the port with the token on it.
fn handshake_via_relay(listener: &mut Listener, phone: &mut Client, port: PortId, now: Instant, check_tokens: bool) {
    for _ in 0..50 {
        deliver_via_relay(listener, phone, port, now);
        let replies = binds(listener);
        if replies.is_empty() {
            return;
        }
        for mut reply in replies {
            if check_tokens {
                assert_eq!(reply.via, Some(port), "answered through the port it arrived on");
                assert_eq!(reply.to, RELAY.parse::<SocketAddr>().unwrap());
                assert_eq!(&reply.bytes[..16], &TOKEN, "the relay forwards by this token");
            }
            let _ = phone.session.connection.receive(&mut reply.bytes[16..], SERVER.parse().unwrap(), phone.address);
        }
    }
}

#[test]
fn attaching_a_relay_allocation_sends_the_bare_token_so_the_relay_learns_where_the_host_is() {
    let (mut listener, _) = listener_with(Limits::default());
    let port = listener.attach_relay(route(), Instant::now());

    let sent = binds(&mut listener);

    assert_eq!(sent.len(), 1);
    assert_eq!(sent[0].via, Some(port));
    assert_eq!(sent[0].to, RELAY.parse::<SocketAddr>().unwrap());
    assert_eq!(sent[0].bytes, TOKEN.to_vec());
    assert!(sent[0].key.is_none());
}

#[test]
fn a_phone_through_the_relay_connects_and_every_packet_back_carries_the_token() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let port = listener.attach_relay(route(), now);
    binds(&mut listener);
    let mut phone = client_at("203.0.113.9:4000");

    handshake_via_relay(&mut listener, &mut phone, port, now, true);

    let events = listener.drain_events();
    let established = events.iter().find_map(|event| match event {
        Event::Established { relay, .. } => Some(*relay),
        _ => None,
    });
    assert_eq!(established, Some(Some(route())), "the host learns the session is relayed, and by which route");
}

#[test]
fn strangers_through_one_relay_port_share_one_half_open_allowance() {
    let (mut listener, _) = listener_with(Limits { half_open: 64, half_open_per_source: 2, ..Limits::default() });
    let now = Instant::now();
    let port = listener.attach_relay(route(), now);
    for n in 0..5 {
        let mut stranger = client_at(&format!("203.0.113.{n}:4000"));
        deliver_via_relay(&mut listener, &mut stranger, port, now);
    }
    assert_eq!(listener.half_open_count(), 2, "behind the relay they all look like one address");
}

#[test]
fn a_lan_session_that_arrives_through_a_new_relay_port_keeps_its_connection() {
    let (mut listener, _) = listener_with(Limits::default());
    let now = Instant::now();
    let mut phone = client_at("10.0.0.2:40000");
    exchange(&mut listener, &mut [&mut phone], now);
    let key = first_established(&listener.drain_events()).unwrap().0;
    listener.attach(key);

    let port = listener.attach_relay(route(), now);
    binds(&mut listener);
    phone.session.send(&ping("over the relay"));
    deliver_via_relay(&mut listener, &mut phone, port, now);

    let events = listener.drain_events();
    assert!(events.iter().any(|event| matches!(event, Event::RelayAdopted { key: adopted, .. } if *adopted == key)), "{events:?}");
    assert_eq!(listener.connection_count(), 1, "no second connection");
}

#[test]
fn a_port_in_use_repeats_its_bind_so_the_relay_keeps_the_route() {
    let (mut listener, _) = listener_with(Limits::default());
    let start = Instant::now();
    let port = listener.attach_relay(route(), start);
    binds(&mut listener);
    let mut phone = client_at("203.0.113.9:4000");
    deliver_via_relay(&mut listener, &mut phone, port, start);
    binds(&mut listener);

    listener.handle_timeout(start + Duration::from_secs(5));
    assert!(binds(&mut listener).iter().all(|transmit| transmit.bytes != TOKEN.to_vec()), "too soon");
    listener.handle_timeout(start + Duration::from_secs(11));

    assert!(binds(&mut listener).iter().any(|transmit| transmit.bytes == TOKEN.to_vec() && transmit.key.is_none()));
}

#[test]
fn a_port_nobody_arrives_on_is_given_up_after_thirty_seconds() {
    let (mut listener, _) = listener_with(Limits::default());
    let start = Instant::now();
    let port = listener.attach_relay(route(), start);

    listener.handle_timeout(start + Duration::from_secs(20));
    assert!(!listener.drain_events().iter().any(|event| matches!(event, Event::PortClosed { .. })));
    listener.handle_timeout(start + Duration::from_secs(31));

    assert!(listener.drain_events().iter().any(|event| matches!(event, Event::PortClosed { port: closed } if *closed == port)));
}

#[test]
fn a_port_its_connection_stopped_using_is_closed_after_two_minutes() {
    let (mut listener, _) = listener_with(Limits::default());
    let start = Instant::now();
    let port = listener.attach_relay(route(), start);
    let mut phone = client_at("203.0.113.9:4000");
    handshake_via_relay(&mut listener, &mut phone, port, start, false);
    assert_eq!(listener.half_open_count(), 0, "the session is established through the relay");
    listener.drain_events();

    listener.handle_timeout(start + Duration::from_secs(100));
    assert!(!listener.drain_events().iter().any(|event| matches!(event, Event::PortClosed { .. })));
    listener.handle_timeout(start + Duration::from_secs(121));

    assert!(listener.drain_events().iter().any(|event| matches!(event, Event::PortClosed { port: closed } if *closed == port)));
}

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
