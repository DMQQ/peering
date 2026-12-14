//! The paths a connection can use: what quiche measures on the one in use, probing and moving to another, and the
//! connection ids a move spends.

use std::net::SocketAddr;
use std::time::Duration;

use quiche::ConnectionId;

use super::{random_connection_id, Connection};

/// What quiche has measured about the path in use now.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PathSample {
    pub round_trip: Duration,
    pub minimum_round_trip: Duration,
    pub congestion_window_bytes: usize,
    /// Bytes a second the peer acknowledged recently; low when little was sent.
    pub delivery_rate_bytes_per_second: u64,
    /// The congestion controller's estimate of the path's capacity, bytes a second; zero when it gives none.
    pub bandwidth_bytes_per_second: u64,
    pub lost_bytes: u64,
    pub sent_bytes: u64,
    /// The peer's address on this path.
    pub peer: SocketAddr,
}

/// A change to the paths a connection can use, as quiche reported it.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PathEvent {
    /// A server saw a packet from an address it had not heard from.
    New { local: SocketAddr, peer: SocketAddr },
    Validated { local: SocketAddr, peer: SocketAddr },
    FailedValidation { local: SocketAddr, peer: SocketAddr },
    Closed { local: SocketAddr, peer: SocketAddr },
    /// A server saw the peer carry on from a new, validated address.
    PeerMigrated { local: SocketAddr, peer: SocketAddr },
}

impl Connection {
    /// The path sending now, found by its flag: after a move the first path is the one left behind, and its stale figures
    /// would set the bitrate for the new one.
    pub fn path_sample(&self) -> Option<PathSample> {
        let stats = self.inner.path_stats().find(|stats| stats.active).or_else(|| self.inner.path_stats().next())?;
        Some(PathSample {
            round_trip: stats.rtt,
            minimum_round_trip: stats.min_rtt.unwrap_or(stats.rtt),
            congestion_window_bytes: stats.cwnd,
            delivery_rate_bytes_per_second: stats.delivery_rate,
            bandwidth_bytes_per_second: stats.max_bandwidth.unwrap_or(0),
            lost_bytes: stats.lost_bytes,
            sent_bytes: stats.sent_bytes,
            peer: stats.peer_addr,
        })
    }

    /// Path changes since the last call.
    pub fn path_events(&mut self) -> Vec<PathEvent> {
        let mut events = Vec::new();
        while let Some(event) = self.inner.path_event_next() {
            match event {
                quiche::PathEvent::New(local, peer) => events.push(PathEvent::New { local, peer }),
                quiche::PathEvent::Validated(local, peer) => events.push(PathEvent::Validated { local, peer }),
                quiche::PathEvent::FailedValidation(local, peer) => events.push(PathEvent::FailedValidation { local, peer }),
                quiche::PathEvent::Closed(local, peer) => events.push(PathEvent::Closed { local, peer }),
                quiche::PathEvent::PeerMigrated(local, peer) => {
                    // The end that is followed asks too, so its losses in the switch show as quickly as the mover's.
                    self.ask_for_acknowledgement();
                    events.push(PathEvent::PeerMigrated { local, peer });
                }
                // The peer reusing an id on a second path is not something Peering acts on.
                quiche::PathEvent::ReusedSourceConnectionId(..) => {}
            }
        }
        events
    }

    /// Starts validating a path to `peer` from `local` without moving to it. Client only.
    pub fn probe_path(&mut self, local: SocketAddr, peer: SocketAddr) -> Result<(), quiche::Error> {
        self.inner.probe_path(local, peer).map(|_| ())
    }

    /// Whether quiche already validated the path. It raises `Validated` once, so a caller that probes a path it validated
    /// earlier waits for an event that never comes: it asks this first and settles on the path instead.
    pub fn is_path_validated(&self, local: SocketAddr, peer: SocketAddr) -> bool {
        self.inner.is_path_validated(local, peer).unwrap_or(false)
    }

    /// Moves sending to a path, validated or not. Client only.
    pub fn migrate(&mut self, local: SocketAddr, peer: SocketAddr) -> Result<(), quiche::Error> {
        self.inner.migrate(local, peer)?;
        self.ask_for_acknowledgement();
        Ok(())
    }

    /// An ack-eliciting packet at once, so the peer's acknowledgement shows within one round trip what a path switch lost,
    /// instead of after a retransmit timeout. Nothing to send before the handshake is done.
    fn ask_for_acknowledgement(&mut self) {
        if self.inner.is_established() {
            let _ = self.inner.send_ack_eliciting();
        }
    }

    /// quiche's counters for the whole connection, for a log line when the control channel goes quiet: a ping that went
    /// missing over a route that carried everything else shows here as losses or resends.
    pub fn transfer_summary(&self) -> String {
        let stats = self.inner.stats();
        format!(
            "packets in {}, out {}, lost {} ({} spurious), resent {} with {} B of stream data, datagrams in {}, out {}, paths {}",
            stats.recv,
            stats.sent,
            stats.lost,
            stats.spurious_lost,
            stats.retrans,
            stats.stream_retrans_bytes,
            stats.dgram_recv,
            stats.dgram_sent,
            stats.paths_count,
        )
    }

    /// Moves sending to a new local address, keeping the peer's. For a phone that changed network.
    pub fn migrate_source(&mut self, local: SocketAddr) -> Result<(), quiche::Error> {
        let peer = self.inner.path_stats().find(|stats| stats.active).ok_or(quiche::Error::InvalidState)?.peer_addr;
        self.migrate(local, peer)
    }

    /// Moving paths needs spare connection ids on both ends, or a probe or migration fails with `OutOfIdentifiers`. Each move
    /// uses one, and the peer's retiring the old one is what frees room for a new one, which is not tied to any path event, so
    /// this is called on every activity: it does nothing while the peer holds all it may.
    pub fn top_up_spare_connection_ids(&mut self) {
        if !self.inner.is_established() {
            return;
        }
        while self.inner.scids_left() > 0 {
            let (Ok(id), Ok(token)) = (random_connection_id(), random_connection_id()) else { return };
            let token = u128::from_be_bytes(token);
            if self.inner.new_scid(&ConnectionId::from_ref(&id), token, true).is_err() {
                return;
            }
        }
    }

    /// How many of the peer's connection ids are unused: each is one more move this end can make.
    pub fn spare_ids_available(&self) -> usize {
        self.inner.available_dcids()
    }
}
