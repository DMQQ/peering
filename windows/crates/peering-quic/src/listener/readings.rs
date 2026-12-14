//! What a connection reports about itself, for the owner to read: queued bytes, what quiche measures on the path in use, and
//! where the peer is.

use std::net::IpAddr;

use super::{ConnectionKey, Listener};

impl Listener {
    /// Stream bytes queued for the connection that quiche has not taken yet: how far a sender is running ahead of the path.
    pub fn unsent_bytes(&self, key: ConnectionKey) -> usize {
        self.entries.get(&key).map_or(0, |entry| entry.session.unsent_bytes())
    }

    /// What quiche measures about the connection's path, once it exists.
    pub fn path_sample(&self, key: ConnectionKey) -> Option<crate::connection::PathSample> {
        self.entries.get(&key)?.session.connection.path_sample()
    }

    /// quiche's loss and resend counters for the connection, for a log line when it goes quiet.
    pub fn transfer_summary(&self, key: ConnectionKey) -> Option<String> {
        self.entries.get(&key).map(|entry| entry.session.connection.transfer_summary())
    }

    /// The peer's address on the path in use, unless that path runs through a relay, where the address is the relay's.
    pub fn direct_peer_address(&self, key: ConnectionKey) -> Option<IpAddr> {
        let entry = self.entries.get(&key)?;
        let peer = entry.session.connection.path_sample()?.peer;
        (!entry.reply_via.contains_key(&peer)).then_some(peer.ip())
    }

    /// Datagram bytes queued for the connection and not yet sent.
    pub fn datagram_backlog_bytes(&self, key: ConnectionKey) -> usize {
        self.entries.get(&key).map_or(0, |entry| entry.session.connection.datagram_backlog_bytes())
    }

    pub fn peer_address(&self, key: ConnectionKey) -> Option<IpAddr> {
        self.entries.get(&key).map(|entry| entry.address)
    }
}
