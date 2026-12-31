//! What the host reads from, and tells, the transport under a session: measurements to set the picture's bitrate from, and
//! the parity the viewer's loss calls for. Only a QUIC session has one.

use std::time::Duration;

/// What the transport has measured about the path in use now.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct LinkReading {
    /// Picture datagrams queued and not yet sent: the sign the bitrate is above what the path carries.
    pub backlog_bytes: usize,
    pub delivery_rate_bytes_per_second: u64,
    /// The congestion controller's estimate of the path's capacity.
    pub bandwidth_bytes_per_second: u64,
    pub round_trip: Duration,
    pub minimum_round_trip: Duration,
    /// Where the peer is on the path in use now, when that is a path between the two devices themselves. `None` for a path
    /// through the relay, which says nothing about the network the phone is on. It changes when the session moves.
    pub peer: Option<std::net::IpAddr>,
    /// The far end of the path in use now, the relay's own included: the two totals below are that path's.
    pub path: Option<std::net::SocketAddr>,
    pub sent_bytes: u64,
    pub lost_bytes: u64,
}

pub trait LinkControl: Send + Sync {
    /// `None` until the path has been measured, or after the connection ended.
    fn reading(&self) -> Option<LinkReading>;
    /// Parity chunks per this many picture chunks from now on. The caller has already clamped it.
    fn set_parity_group(&self, group: usize);
    /// The peer has proved who it is: the connection may now carry the large frames it held back from a stranger.
    fn prove_peer(&self) {}
}
