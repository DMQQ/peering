//! Which address a site connection is counted against.
//!
//! A direct peer is counted at accept. A loopback peer is a local proxy carrying many clients, so it
//! is counted once its first request names the client, through the same trusted-only-from-loopback
//! rule signalling uses.

use std::net::IpAddr;
use std::sync::Arc;

use tracing::warn;

use crate::client_ip::{forwarded_address, is_loopback};
use crate::limits::{PeerLimiter, Permit};

/// What the accept loop decided about a new connection.
pub(super) enum Admission {
    Admitted { _held: Permit },
    /// A loopback peer, counted once its first request head is read.
    Deferred(IpAddr),
    Refused,
}

pub(super) fn at_accept(limiter: &Arc<PeerLimiter>, peer: IpAddr) -> Admission {
    if is_loopback(peer) {
        return Admission::Deferred(peer);
    }
    match limiter.admit_web(peer) {
        Some(permit) => Admission::Admitted { _held: permit },
        None => Admission::Refused,
    }
}

/// Counts a deferred connection against the client its first request names.
pub(super) fn after_head(limiter: &Arc<PeerLimiter>, peer: IpAddr, head: &str) -> Option<Permit> {
    let header = limiter.client_header();
    let forwarded = forwarded_address(peer, &header_map(head), header);
    if forwarded.is_none() && limiter.first_headerless_loopback() {
        warn!(header = ?header, "a loopback site request carried no usable client address header; per-address limits do nothing until the proxy sets it");
    }
    limiter.admit_web(forwarded.unwrap_or(peer))
}

fn header_map(head: &str) -> http::HeaderMap {
    let mut map = http::HeaderMap::new();
    for line in head.split("\r\n").skip(1) {
        let Some((name, value)) = line.split_once(':') else { continue };
        let (Ok(name), Ok(value)) =
            (http::HeaderName::from_bytes(name.trim().as_bytes()), http::HeaderValue::from_str(value.trim()))
        else {
            continue;
        };
        map.append(name, value);
    }
    map
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::limits::IpLimits;

    fn limiter(web_connections: usize) -> Arc<PeerLimiter> {
        Arc::new(PeerLimiter::new(IpLimits { web_connections, ..IpLimits::default() }))
    }

    const HEAD: &str = "GET / HTTP/1.1\r\nHost: getpeering.app\r\nX-Real-IP: 203.0.113.9\r\n\r\n";

    #[test]
    fn a_loopback_proxy_is_counted_per_forwarded_client() {
        let limiter = limiter(1);
        let loopback: IpAddr = "127.0.0.1".parse().unwrap();
        assert!(matches!(at_accept(&limiter, loopback), Admission::Deferred(_)));
        let first = after_head(&limiter, loopback, HEAD).expect("first connection from the client");
        assert!(after_head(&limiter, loopback, HEAD).is_none(), "a second one from the same client is over the limit");
        let other = HEAD.replace("203.0.113.9", "203.0.113.10");
        assert!(after_head(&limiter, loopback, &other).is_some(), "a different client is unaffected");
        drop(first);
        assert!(after_head(&limiter, loopback, HEAD).is_some());
    }

    #[test]
    fn a_direct_peer_cannot_name_another_address() {
        let limiter = limiter(1);
        let peer: IpAddr = "198.51.100.4".parse().unwrap();
        let Admission::Admitted { _held } = at_accept(&limiter, peer) else { panic!("a direct peer is counted at accept") };
        assert!(matches!(at_accept(&limiter, peer), Admission::Refused));
        assert!(after_head(&limiter, peer, HEAD).is_none(), "the header is ignored, so it is still counted as itself");
    }

    #[test]
    fn a_headerless_loopback_request_stays_exempt() {
        let limiter = limiter(1);
        let loopback: IpAddr = "127.0.0.1".parse().unwrap();
        let head = "GET / HTTP/1.1\r\nHost: getpeering.app\r\n\r\n";
        let _first = after_head(&limiter, loopback, head).unwrap();
        assert!(after_head(&limiter, loopback, head).is_some());
    }
}
