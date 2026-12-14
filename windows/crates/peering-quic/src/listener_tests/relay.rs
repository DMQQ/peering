use std::time::{Duration, Instant};

use super::*;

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
