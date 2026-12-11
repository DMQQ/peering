//! Peer-address disclosure: telling one end where the other was last seen, so the two can try a
//! direct path.

use std::net::SocketAddr;

use super::routes::{fold, lock, VideoRoutes};
use super::Token;

/// Payload datagrams each end must have had forwarded before either is told where the other is.
/// A stranger who knows a Mac's id gets a session but fails the handshake, which is a handful of
/// packets each way; a paired session passes this within its first second of video.
pub(super) const PEER_ADDRESS_AFTER_DATAGRAMS: u64 = 8;

impl VideoRoutes {
    /// Where one end's *peer* was last seen, if it has been seen at all.
    ///
    /// The same lookup [`route`](Self::route) does, minus the binding, and read-only: this answers a
    /// question that arrived over signalling rather than a datagram, so there is no sender to bind
    /// and nothing to forward. The lookup is by token rather than by session because a token is what
    /// tells the relay *which* of the two slots is asking, the address that comes back is the
    /// other one.
    ///
    /// `None` covers both "no session holds this token" and "the peer has not spoken yet", and the
    /// two are deliberately one answer: to the only question the caller has, is there anywhere to
    /// point this end, they are the same fact, and a distinct error for each would invite the
    /// client to treat one as retryable and the other as fatal when both are simply early.
    /// Where the *other* end of this session is, spoken in a way the asker can use.
    ///
    /// **The spelling is the whole of this function, and getting it wrong made the direct path
    /// impossible for everybody.** This socket is bound on `[::]`, so a datagram from a client on
    /// IPv4 arrives with a v4-mapped source address and renders as `::ffff:203.0.113.7`. The asker
    /// has an `AF_INET` socket, because that is what resolving the relay over IPv4 gives it, and
    /// `getaddrinfo` with `AF_INET` and `AI_NUMERICHOST` **refuses a v4-mapped literal outright**:
    ///
    /// ```text
    /// ::ffff:203.0.113.7   AF_INET   -> fails
    /// 203.0.113.7          AF_INET   -> works
    /// 203.0.113.7          AF_INET6  -> fails
    /// 2001:db8::1          AF_INET6  -> works
    /// ```
    ///
    /// Neither end could resolve what this handed it, both call sites discard the error, and so
    /// neither ever sent a probe and neither ever said so. Every session stayed on the relay and
    /// the whole feature was inert, which looked exactly like two NATs that would not cooperate.
    ///
    /// So the mapping is folded away for a v4 asker, and a peer in the *other* family is not
    /// offered at all: an address the asker's socket cannot parse is worse than no answer, because
    /// the answer is what the asker retries on and "no address yet" is at least honest.
    pub fn peer_address(&self, token: &Token) -> Option<SocketAddr> {
        let inner = lock(&self.inner);
        let route = inner.routes.get(token)?;
        let peer_route = inner.routes.get(&route.peer)?;
        if route.datagrams < PEER_ADDRESS_AFTER_DATAGRAMS || peer_route.datagrams < PEER_ADDRESS_AFTER_DATAGRAMS {
            return None;
        }
        let peer = fold(peer_route.addr?);

        // The asker's own address is what says which spelling it can parse, and on the very first
        // ask it is often not known yet: the client asks before it has sent anything, because the
        // answer is what tells it where to send. That is ordinary and the caller asks again; what
        // it gets in the meantime is the peer folded, which is still better than the raw form,
        // because the raw form is what nothing could parse.
        let Some(mine) = route.addr.map(fold) else { return Some(peer) };

        match (mine, peer) {
            (SocketAddr::V4(_), SocketAddr::V4(_)) | (SocketAddr::V6(_), SocketAddr::V6(_)) => {
                Some(peer)
            }
            // One end on IPv4 and the other on IPv6, with no common address family: there is no
            // path between them to find, and saying nothing is the accurate answer.
            _ => None,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::session::test_support::*;
    use std::net::Ipv4Addr;

    /// What `recv_from` on a dual-stack socket reports for a client that is on IPv4: an IPv6
    /// address with the IPv4 one inside it. This is the shape the bug was made of, so the tests
    /// have to be able to produce it.
    fn mapped(a: u8, b: u8, c: u8, d: u8, port: u16) -> SocketAddr {
        SocketAddr::new(
            std::net::IpAddr::V6(Ipv4Addr::new(a, b, c, d).to_ipv6_mapped()),
            port,
        )
    }

    /// Both ends heard from, then enough video each way to count as a session that is talking.
    fn converse(routes: &VideoRoutes, client: SocketAddr, host: SocketAddr) {
        routes.route(&CLIENT, client);
        routes.route(&HOST, host);
        for _ in 0..PEER_ADDRESS_AFTER_DATAGRAMS {
            routes.route_sized(&CLIENT, client, 100);
            routes.route_sized(&HOST, host, 100);
        }
    }

    /// The bug that made the direct path impossible for everybody.
    ///
    /// This socket is bound on `[::]`, so a client on IPv4 is seen as `::ffff:a.b.c.d`. That string
    /// resolves under `AF_INET6` and **fails under `AF_INET`**, which is the family the client's
    /// socket actually has. So both ends were handed an address neither could parse, both discarded
    /// the error, and neither ever sent a probe. Every session stayed on the relay, which on screen
    /// is indistinguishable from two NATs that will not cooperate.
    #[test]
    fn an_ipv4_peer_is_given_as_ipv4_and_not_as_a_mapped_ipv6_address() {
        let routes = VideoRoutes::new();
        routes.open(&[CLIENT, HOST]);

        // What `recv_from` on a dual-stack socket hands back for an IPv4 client.
        converse(&routes, mapped(203, 0, 113, 7, 4000), mapped(198, 51, 100, 9, 5000));

        assert_eq!(
            routes.peer_address(&HOST),
            Some(SocketAddr::from((Ipv4Addr::new(203, 0, 113, 7), 4000))),
            "the asker is on IPv4, so the answer has to be a plain IPv4 address"
        );
        assert!(routes.peer_address(&HOST).unwrap().is_ipv4());

        // And the same in the other direction, because both ends ask.
        assert_eq!(
            routes.peer_address(&CLIENT),
            Some(SocketAddr::from((Ipv4Addr::new(198, 51, 100, 9), 5000)))
        );
    }

    /// And when the two ends are in different families there is nothing to hand over, because an
    /// address the asker's socket cannot parse is worse than no answer: the asker retries on an
    /// answer, and "not yet" is at least true.
    #[test]
    fn ends_in_different_families_are_not_introduced() {
        let routes = VideoRoutes::new();
        routes.open(&[CLIENT, HOST]);

        converse(&routes, mapped(203, 0, 113, 7, 4000), SocketAddr::from(([0x2a00, 0x1450, 0x4001, 0, 0, 0, 0, 1], 5000)));

        assert_eq!(routes.peer_address(&HOST), None);
        assert_eq!(routes.peer_address(&CLIENT), None);
    }

    /// A genuine IPv6 peer is offered as IPv6, unfolded, to an asker that is on IPv6.
    #[test]
    fn two_ipv6_ends_are_introduced_as_ipv6() {
        let routes = VideoRoutes::new();
        routes.open(&[CLIENT, HOST]);

        let client = SocketAddr::from(([0x2a00, 0x1450, 0x4001, 0, 0, 0, 0, 2], 4000));
        let host = SocketAddr::from(([0x2a00, 0x1450, 0x4001, 0, 0, 0, 0, 1], 5000));
        converse(&routes, client, host);

        assert_eq!(routes.peer_address(&HOST), Some(client));
        assert_eq!(routes.peer_address(&CLIENT), Some(host));
    }

    /// The introduction the relay can now give: where one end's peer was last seen.
    ///
    /// "Unknown" is the ordinary state of a session whose second end has not started yet, and it is
    /// the state a client asks in, it asks *before* it has sent anything, because the answer is
    /// what tells it where to send. So the `None` here is the expected first answer rather than a
    /// failure, and the tests below are about which end learns what once the datagrams arrive.
    #[test]
    fn a_peer_address_appears_only_once_both_ends_are_talking() {
        let routes = VideoRoutes::new();
        routes.open(&[CLIENT, HOST]);

        assert_eq!(routes.peer_address(&CLIENT), None, "nobody has spoken yet");
        routes.route(&CLIENT, addr(1, 4000));
        routes.route(&HOST, addr(2, 5000));
        assert_eq!(routes.peer_address(&CLIENT), None, "both heard, nothing exchanged yet");

        converse(&routes, addr(1, 4000), addr(2, 5000));
        assert_eq!(routes.peer_address(&CLIENT), Some(addr(2, 5000)));
        assert_eq!(routes.peer_address(&HOST), Some(addr(1, 4000)));
    }

    /// A stranger who knows the Mac's id gets a session, but the Mac answers only its failed
    /// handshake, so the stranger never learns where the Mac is.
    #[test]
    fn a_refused_handshake_does_not_reveal_the_peer_address() {
        let routes = VideoRoutes::new();
        routes.open(&[CLIENT, HOST]);
        let (stranger, mac) = (addr(1, 4000), addr(2, 5000));
        routes.route(&CLIENT, stranger);
        routes.route(&HOST, mac);
        for _ in 0..6 {
            routes.route_sized(&CLIENT, stranger, 1200);
            routes.route_sized(&HOST, mac, 1200);
        }
        for _ in 0..100 {
            routes.route_sized(&CLIENT, stranger, 1200);
        }
        assert_eq!(routes.peer_address(&CLIENT), None);
    }

    /// A carrier NAT that moves a mapping mid-session is the thing the binding exists for, and the
    /// answer has to move with it: an end told an address that stopped working would try the direct
    /// path, fail, and fall back, which is survivable but is exactly the latency this is for.
    #[test]
    fn a_peer_address_follows_a_rebind() {
        let routes = VideoRoutes::new();
        routes.open(&[CLIENT, HOST]);
        converse(&routes, addr(1, 4000), addr(2, 5000));

        routes.route(&HOST, addr(2, 6001));

        assert_eq!(routes.peer_address(&CLIENT), Some(addr(2, 6001)));
    }

    /// Nothing is learned by asking with a token the table does not hold, and asking must not be a
    /// way to put anything *into* the table either, the write path is `route`, and it needs a
    /// datagram.
    #[test]
    fn an_unknown_token_has_no_peer_address() {
        let routes = VideoRoutes::new();
        assert_eq!(routes.peer_address(&token(9)), None);

        routes.open(&[CLIENT, HOST]);
        assert_eq!(
            routes.peer_address(&token(9)),
            None,
            "and stays unknown once a session exists"
        );
    }
}
