use super::*;
use crate::session::test_support::*;

fn routes() -> VideoRoutes {
    VideoRoutes::new()
}

#[test]
fn each_end_has_its_own_slot_regardless_of_who_speaks_first() {
    // The host speaks first and still lands in slot 1. Slots follow the token, not arrival
    // order, otherwise "slot 0" in a log would mean the phone or the Mac depending on which
    // datagram won a race, and there would be no way to tell which.
    let table = routes();
    table.open(&[CLIENT, HOST]);

    assert_eq!(table.route(&HOST, addr(2, 6000)), Routed::NoPeer);
    assert_eq!(table.route(&CLIENT, addr(1, 5000)), Routed::Peer(addr(2, 6000)));
    assert_eq!(table.route(&HOST, addr(2, 6000)), Routed::Peer(addr(1, 5000)));
}

#[test]
fn closing_a_session_reports_the_payload_each_end_sent() {
    let table = routes();
    table.open(&[CLIENT, HOST]);

    table.route_sized(&CLIENT, addr(1, 5000), 0);
    table.route_sized(&HOST, addr(2, 6000), 1200);
    table.route_sized(&HOST, addr(2, 6000), 800);
    table.route_sized(&CLIENT, addr(1, 5000), 40);

    let usage = table.close(&[CLIENT, HOST]);
    assert_eq!(
        (
            usage.from_client_datagrams,
            usage.from_client_bytes,
            usage.from_host_datagrams,
            usage.from_host_bytes,
        ),
        (1, 40, 2, 2000)
    );
    assert!(usage.client_bound && usage.host_bound);
    assert!(usage.first_from_host.is_some());
}

#[test]
fn datagrams_with_nowhere_to_go_are_not_counted() {
    let table = routes();
    table.open(&[CLIENT, HOST]);

    assert_eq!(table.route_sized(&HOST, addr(2, 6000), 1200), Routed::NoPeer);
    let usage = table.close(&[CLIENT, HOST]);
    assert_eq!(usage.from_host_datagrams, 0);
    assert!(usage.first_from_host.is_none());
}

#[test]
fn a_session_whose_ends_never_sent_a_datagram_reports_both_unbound() {
    let table = routes();
    table.open(&[CLIENT, HOST]);
    table.route_sized(&CLIENT, addr(1, 5000), 0);

    let usage = table.close(&[CLIENT, HOST]);
    assert!(usage.client_bound, "a bare token binds");
    assert!(!usage.host_bound, "the host never spoke");
}

#[test]
fn an_end_that_moves_takes_its_slot_with_it() {
    // The case the whole address-is-the-binding rule exists for: a carrier NAT moves the
    // phone's mapping mid-session. Its next datagram, from the new address, is the re-bind , 
    // there is no second handshake, and no state that has to be replaced carefully. This is the
    // one failure the video path cannot recover from by reconnecting, because datagrams have no
    // connection to re-establish.
    let table = routes();
    table.open(&[CLIENT, HOST]);
    table.route(&CLIENT, addr(1, 5000));
    table.route(&HOST, addr(2, 6000));

    assert_eq!(
        table.route(&CLIENT, addr(1, 7000)),
        Routed::Peer(addr(2, 6000)),
        "same slot, new address, and the peer is still there"
    );
    assert_eq!(
        table.route(&HOST, addr(2, 6000)),
        Routed::Peer(addr(1, 7000)),
        "the host follows the phone to where it moved"
    );
}

#[test]
fn a_token_can_only_move_its_own_slot() {
    // Presenting the Mac's token moves the Mac. It does not let whoever holds it take the
    // client's slot, which one shared token could not have expressed.
    let table = routes();
    table.open(&[CLIENT, HOST]);
    table.route(&CLIENT, addr(1, 5000));
    table.route(&HOST, addr(2, 6000));

    assert_eq!(table.route(&HOST, addr(2, 7000)), Routed::Peer(addr(1, 5000)));
    assert_eq!(table.route(&CLIENT, addr(1, 5000)), Routed::Peer(addr(2, 7000)));
}

#[test]
fn a_live_slot_cannot_be_moved_to_another_ip() {
    let table = routes();
    table.open(&[CLIENT, HOST]);
    let start = Instant::now();
    table.route_at(&CLIENT, addr(1, 5000), 0, start);
    table.route_at(&HOST, addr(2, 6000), 0, start);

    let soon = start + Duration::from_secs(10);
    assert_eq!(table.route_at(&HOST, addr(9, 6000), 100, soon), Routed::Dropped);
    assert_eq!(table.route_at(&CLIENT, addr(1, 5000), 0, soon), Routed::Peer(addr(2, 6000)));
}

#[test]
fn a_slot_that_went_quiet_may_move_to_another_ip() {
    let table = routes();
    table.open(&[CLIENT, HOST]);
    let start = Instant::now();
    table.route_at(&CLIENT, addr(1, 5000), 0, start);
    table.route_at(&HOST, addr(2, 6000), 0, start);

    let later = start + FOREIGN_REBIND_AFTER;
    assert_eq!(table.route_at(&CLIENT, addr(3, 5000), 0, later), Routed::Peer(addr(2, 6000)));
    assert_eq!(table.route_at(&HOST, addr(2, 6000), 0, later), Routed::Peer(addr(3, 5000)));
}

#[test]
fn an_address_that_holds_the_other_slot_cannot_claim_this_one() {
    // The one shape of traffic that must not be forwarded. If the Mac's address could claim the
    // phone's slot, the relay would send the Mac's datagrams to the Mac: a reflection, and a
    // stream that never drains. It is also what two ends behind one NAT look like, where every
    // forward would be the same reflection.
    let table = routes();
    table.open(&[CLIENT, HOST]);
    table.route(&CLIENT, addr(1, 5000));
    table.route(&HOST, addr(2, 6000));

    assert_eq!(
        table.route(&CLIENT, addr(2, 6000)),
        Routed::Dropped,
        "the Mac's address cannot claim the phone's slot"
    );

    // And nothing moved while it tried: both ends are exactly where they were.
    assert_eq!(table.route(&CLIENT, addr(1, 5000)), Routed::Peer(addr(2, 6000)));
    assert_eq!(table.route(&HOST, addr(2, 6000)), Routed::Peer(addr(1, 5000)));
}

#[test]
fn a_token_that_was_never_issued_routes_nothing() {
    let table = routes();
    table.open(&[CLIENT, HOST]);

    assert_eq!(table.route(&token(9), addr(1, 5000)), Routed::Dropped);
    assert_eq!(table.route(&CLIENT, addr(1, 5000)), Routed::NoPeer);
    assert_eq!(table.route(&token(9), addr(1, 5000)), Routed::Dropped);
}

#[test]
fn a_bound_end_with_no_peer_yet_has_nowhere_to_send() {
    // What the second end's arrival changes. Not an error, and not a drop: the session is fine
    // and the frames that arrive before its other half has spoken are simply early.
    let table = routes();
    table.open(&[CLIENT, HOST]);

    assert_eq!(table.route(&CLIENT, addr(1, 5000)), Routed::NoPeer);
    assert_eq!(table.route(&HOST, addr(2, 6000)), Routed::Peer(addr(1, 5000)));
}

#[test]
fn many_sessions_share_the_table_without_crossing() {
    // The property the shared socket is for: one table holds them all, and a token finds its
    // own session and nobody else's. Twenty is arbitrary; what it catches is a lookup that
    // would have been right with one session in the table and wrong with two.
    let table = routes();
    const SESSIONS: u8 = 20;

    for n in 0..SESSIONS {
        table.open(&[token(n * 2 + 1), token(n * 2 + 2)]);
    }
    assert_eq!(table.len(), SESSIONS as usize);

    for n in 0..SESSIONS {
        let client = token(n * 2 + 1);
        let host = token(n * 2 + 2);
        let client_addr = addr(10, 5000 + u16::from(n));
        let host_addr = addr(11, 6000 + u16::from(n));

        assert_eq!(table.route(&host, host_addr), Routed::NoPeer);
        assert_eq!(
            table.route(&client, client_addr),
            Routed::Peer(host_addr),
            "session {n} must find its own host"
        );
        assert_eq!(
            table.route(&host, host_addr),
            Routed::Peer(client_addr),
            "and back, to its own client"
        );
    }
}

#[test]
fn closing_a_session_retires_both_of_its_tokens() {
    let table = routes();
    table.open(&[CLIENT, HOST]);
    table.route(&CLIENT, addr(1, 5000));
    assert_eq!(table.len(), 1);

    table.close(&[CLIENT, HOST]);

    assert_eq!(table.len(), 0);
    assert_eq!(table.route(&CLIENT, addr(1, 5000)), Routed::Dropped);
    assert_eq!(table.route(&HOST, addr(2, 6000)), Routed::Dropped);
}

#[test]
fn reaping_takes_a_whole_session_and_leaves_a_silent_neighbour() {
    let table = routes();
    table.open(&[CLIENT, HOST]);
    table.open(&[token(3), token(4)]);
    table.route(&CLIENT, addr(1, 5000));
    table.route(&HOST, addr(2, 6000));

    // `Duration::ZERO` is "longer than any silence": every session that has a clock goes, and a
    // session with no clock at all cannot be reached by any timeout. That is the whole rule in
    // one call, with no sleeping and so no flake.
    assert_eq!(table.reap(Duration::ZERO), 1);
    assert_eq!(table.len(), 1, "the session that has not spoken is still there");

    // Both halves of the reaped session went, not just the one that happened to be looked at
    // first: a route left behind forwards for an end that no longer has a peer.
    assert_eq!(table.route(&CLIENT, addr(1, 5000)), Routed::Dropped);
    assert_eq!(table.route(&HOST, addr(2, 6000)), Routed::Dropped);

    // And the neighbour is untouched, binds, and has nowhere to send yet.
    assert_eq!(table.route(&token(3), addr(3, 7000)), Routed::NoPeer);
}

#[test]
fn a_session_that_never_spoke_is_not_expired_by_the_video_clock() {
    // Unstarted, not idle. The registry's own sweep ends sessions that were never used; a
    // timeout here would take a session's routes away while its two ends are still connecting,
    // which is the ordinary state of every session for the first second of its life.
    let table = routes();
    table.open(&[CLIENT, HOST]);

    assert_eq!(table.reap(Duration::ZERO), 0);
    assert_eq!(table.len(), 1, "still open for business");
    assert_eq!(table.route(&CLIENT, addr(1, 5000)), Routed::NoPeer);
}

/// A timed test, deliberately: the one property here that is about the clock rather than about
/// the table, and the one a client's keepalive timer exists for. The margins are wide, eight
/// keepalives' worth of slack against the timeout, so a busy machine slows the test down
/// rather than failing it.
#[tokio::test]
async fn a_repeated_bare_token_keeps_a_session_off_the_clock() {
    // What a bare-token keepalive buys. A NAT mapping that expires is a session that silently
    // stops receiving video, so a client re-sends its token on a timer; what that has to do
    // here is hold the session open while it is plainly still there, and note that the Mac
    // says nothing at all for the whole of it, which is what a screen that has not changed
    // looks like.
    let ttl = Duration::from_millis(400);
    let table = routes();
    table.open(&[CLIENT, HOST]);
    assert_eq!(table.route(&CLIENT, addr(1, 5000)), Routed::NoPeer);
    assert_eq!(table.route(&HOST, addr(2, 6000)), Routed::Peer(addr(1, 5000)));

    for _ in 0..6 {
        tokio::time::sleep(Duration::from_millis(50)).await;
        assert_eq!(
            table.route(&CLIENT, addr(1, 5000)),
            Routed::Peer(addr(2, 6000)),
            "a bare token is accepted and refreshes the route"
        );
    }

    assert_eq!(
        table.reap(ttl),
        0,
        "six of the timeouts have passed since the session started, and it is still talking"
    );

    tokio::time::sleep(ttl * 2).await;
    assert_eq!(table.reap(ttl), 1, "once the keepalives stop, the session goes");
}

#[test]
fn the_pure_table_lets_a_slot_change_ip_only_after_twenty_five_quiet_seconds() {
    let mut table = Table::default();
    table.open(&[CLIENT, HOST]);
    let start = Instant::now();
    assert_eq!(table.route_at(&CLIENT, addr(1, 4000), 0, start), Routed::NoPeer);
    assert_eq!(table.route_at(&HOST, addr(2, 5000), 0, start), Routed::Peer(addr(1, 4000)));

    let stranger = addr(9, 4000);
    let early = start + FOREIGN_REBIND_AFTER - Duration::from_millis(1);
    assert_eq!(table.route_at(&CLIENT, stranger, 0, early), Routed::Dropped);
    assert_eq!(table.route_at(&CLIENT, stranger, 0, start + FOREIGN_REBIND_AFTER), Routed::Peer(addr(2, 5000)));
}

#[test]
fn the_pure_table_reaps_on_the_clock_it_is_given() {
    let mut table = Table::default();
    table.open(&[CLIENT, HOST]);
    let start = Instant::now();
    table.route_at(&CLIENT, addr(1, 4000), 0, start);
    table.route_at(&HOST, addr(2, 5000), 0, start + Duration::from_secs(10));
    let ttl = Duration::from_secs(60);
    assert_eq!(table.reap_at(start + Duration::from_secs(69), ttl), 0, "the later end's clock decides");
    assert_eq!(table.reap_at(start + Duration::from_secs(70), ttl), 1);
    assert!(table.routes.is_empty());
}
