//! The plain types a listener's owner reads and writes: limits, datagrams to send, and events.

use std::net::{IpAddr, SocketAddr};
use std::time::{Duration, Instant};

use peering_wire::framing::Frame;

use super::RelayRoute;

pub type ConnectionKey = u64;
pub type PortId = u64;

/// Handshakes that have not finished hold TLS state for a stranger; without caps a flood of Initials exhausts the host.
#[derive(Debug, Clone, Copy)]
pub struct Limits {
    pub half_open: usize,
    pub half_open_per_source: usize,
    /// A handshake not done in this is dropped, rather than living out the idle timeout, which is long for a backgrounded phone's sake.
    pub handshake_deadline: Duration,
    /// What a peer may make the host hold before anything is listening: the opening frames are small.
    pub held_frames: usize,
    pub held_bytes: usize,
}

impl Default for Limits {
    fn default() -> Self {
        Self { half_open: 64, half_open_per_source: 8, handshake_deadline: Duration::from_secs(10), held_frames: 64, held_bytes: 256 * 1024 }
    }
}


/// A datagram to send: through `via` when it is a relay port's socket, otherwise the listener's own. `key` is `None` for a
/// bare-token bind or an answered probe, which belong to no connection. The token is already in front of `bytes` where the relay needs it.
#[derive(Debug)]
pub struct Transmit {
    pub key: Option<ConnectionKey>,
    pub via: Option<PortId>,
    pub to: SocketAddr,
    pub bytes: Vec<u8>,
    pub at: Instant,
}

/// Where a connection's packets come from, for the half-open allowance: behind a relay every stranger shares the relay's
/// address, so the port is what is counted.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(super) enum Source {
    Address(IpAddr),
    Port(PortId),
}

#[derive(Debug)]
pub enum Event {
    /// A new connection, before its handshake finishes.
    Opened { key: ConnectionKey, from: SocketAddr, via: Option<PortId> },
    /// The handshake is done; the peer's certificate is known (DER), and the caller checks it against its pins. `relay` is
    /// the route the connection came through, `None` on the LAN.
    Established { key: ConnectionKey, peer_certificate: Option<Vec<u8>>, relay: Option<RelayRoute> },
    /// A connection that already existed arrived through a relay port for the first time: a session carried from the LAN
    /// onto the relay.
    RelayAdopted { key: ConnectionKey, route: RelayRoute },
    /// The port's route is given up; the caller closes its socket.
    PortClosed { port: PortId },
    Frames { key: ConnectionKey, frames: Vec<Frame> },
    /// Once, with the reason when the peer or quiche gave one.
    Closed { key: ConnectionKey, reason: Option<String> },
}
