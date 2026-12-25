//! One connection for Kotlin to drive: packets in, packets out, a timer, frames each way.

use std::net::SocketAddr;
use std::sync::Arc;
use std::time::Duration;

use peering_quic::config::Identity;
use peering_quic::connection::{random_connection_id, Connection, PathEvent, Receipt};
use peering_quic::session::Session;
use peering_wire::framing::{Frame, MessageKind};

use crate::keystore::KotlinSigner;

pub struct Link {
    session: Session,
    last_destination: Option<SocketAddr>,
    peer: SocketAddr,
}

impl Link {
    pub fn client(certificate: &[u8], signer: KotlinSigner, local: &str, peer: &str) -> Option<Self> {
        let mut config = Identity::with_signer(certificate, Arc::new(signer)).quic_config().ok()?;
        let peer = peer.parse().ok()?;
        let connection = Connection::connect(local.parse().ok()?, peer, &mut config).ok()?;
        Some(Self::new(connection, peer))
    }

    pub fn server(certificate: &[u8], pkcs8: &[u8], local: &str, peer: &str) -> Option<Self> {
        let mut config = Identity::from_pkcs8(certificate, pkcs8).ok()?.quic_config().ok()?;
        let peer = peer.parse().ok()?;
        let connection = Connection::accept(random_connection_id().ok()?, None, local.parse().ok()?, peer, &mut config).ok()?;
        Some(Self::new(connection, peer))
    }

    fn new(connection: Connection, peer: SocketAddr) -> Self {
        Self { session: Session::new(connection), last_destination: None, peer }
    }

    pub fn receive(&mut self, packet: &mut [u8], from: &str, to: &str) -> bool {
        let (Ok(from), Ok(to)) = (from.parse(), to.parse()) else { return false };
        // Only a packet quiche counted is hearing the peer: junk and forgeries must not keep a dead path looking alive.
        self.session.connection.receive_counted(packet, from, to) == Receipt::Taken
    }

    pub fn poll_send(&mut self) -> Option<Vec<u8>> {
        self.session.write_unsent();
        let packet = self.session.connection.poll_send()?;
        self.last_destination = Some(packet.to);
        Some(packet.bytes)
    }

    pub fn last_destination(&self) -> Option<String> {
        self.last_destination.map(|address| address.to_string())
    }

    pub fn timeout(&self) -> Option<Duration> {
        self.session.connection.timeout()
    }

    pub fn on_timeout(&mut self) {
        self.session.connection.on_timeout();
    }

    pub fn send_frame(&mut self, kind: u8, payload: Vec<u8>) -> bool {
        MessageKind::from_byte(kind).is_some_and(|kind| self.session.send(&Frame::new(kind, payload)))
    }

    /// Each frame as `kind`, a four byte big endian length, then the payload.
    /// A one byte datagram, which is no frame: both ends drop it unread, and QUIC still has the peer acknowledge it. The
    /// shared connection has no way to ask for a bare ping.
    pub fn keep_alive(&mut self) {
        self.session.connection.send_datagram(&[0]);
    }

    pub fn take_frames(&mut self) -> Result<Vec<u8>, String> {
        let frames = self.session.take_frames().map_err(|error| error.to_string())?;
        let mut packed = Vec::new();
        for frame in frames {
            packed.push(frame.kind as u8);
            packed.extend_from_slice(&u32::try_from(frame.payload.len()).unwrap_or(u32::MAX).to_be_bytes());
            packed.extend_from_slice(&frame.payload);
        }
        Ok(packed)
    }

    pub fn is_established(&self) -> bool {
        self.session.connection.is_established()
    }

    pub fn is_ended(&self) -> bool {
        self.session.connection.is_ended()
    }

    pub fn peer_certificate(&self) -> Option<Vec<u8>> {
        self.session.connection.peer_certificate()
    }

    pub fn close(&mut self, reason: &str) {
        self.session.connection.close(reason);
    }

    pub fn close_reason(&self) -> Option<String> {
        self.session.connection.close_reason()
    }

    pub fn path_figures(&self) -> Option<[i64; 8]> {
        let sample = self.session.connection.path_sample()?;
        let nanos = |duration: Duration| i64::try_from(duration.as_nanos()).unwrap_or(i64::MAX);
        let clamp = |value: u64| i64::try_from(value).unwrap_or(i64::MAX);
        Some([
            nanos(sample.round_trip),
            nanos(sample.minimum_round_trip),
            i64::try_from(sample.congestion_window_bytes).unwrap_or(i64::MAX),
            clamp(sample.delivery_rate_bytes_per_second),
            clamp(sample.bandwidth_bytes_per_second),
            clamp(sample.lost_bytes),
            clamp(sample.sent_bytes),
            i64::try_from(self.session.connection.datagram_backlog_bytes()).unwrap_or(i64::MAX),
        ])
    }

    /// Moves sending to `local` and starts validating that path too: a move alone leaves this end's own check of the path
    /// unanswered, so a caller could not tell that the new route carries traffic both ways.
    pub fn migrate_source(&mut self, local: &str) -> bool {
        let Ok(local) = local.parse::<SocketAddr>() else { return false };
        if self.session.connection.migrate_source(local).is_err() {
            return false;
        }
        let _ = self.session.connection.probe_path(local, self.peer);
        true
    }

    /// Whether quiche already validated the path from `local` to `peer`. A move onto a path it validated earlier raises no event.
    pub fn is_path_validated(&self, local: &str, peer: &str) -> bool {
        match (local.parse(), peer.parse()) {
            (Ok(local), Ok(peer)) => self.session.connection.is_path_validated(local, peer),
            _ => false,
        }
    }

    /// Starts validating the path from `local` to `peer` without moving to it. False when quiche refuses.
    pub fn probe_path(&mut self, local: &str, peer: &str) -> bool {
        match (local.parse(), peer.parse()) {
            (Ok(local), Ok(peer)) => self.session.connection.probe_path(local, peer).is_ok(),
            _ => false,
        }
    }

    /// Moves sending to the path from `local` to `peer`.
    pub fn migrate(&mut self, local: &str, peer: &str) -> bool {
        match (local.parse(), peer.parse()) {
            (Ok(local), Ok(peer)) => self.session.connection.migrate(local, peer).is_ok(),
            _ => false,
        }
    }

    /// What became of the paths since the last call, one `change peer` line each; `change` is the first letter of
    /// validated, failed or closed. The rest are a server's and mean nothing to a phone.
    pub fn path_events(&mut self) -> String {
        let line = |event: PathEvent| match event {
            PathEvent::Validated { peer, .. } => Some(format!("v {peer}\n")),
            PathEvent::FailedValidation { peer, .. } => Some(format!("f {peer}\n")),
            PathEvent::Closed { peer, .. } => Some(format!("c {peer}\n")),
            PathEvent::New { .. } | PathEvent::PeerMigrated { .. } => None,
        };
        self.session.take_path_events().into_iter().filter_map(line).collect()
    }

    pub fn spare_ids(&self) -> usize {
        self.session.connection.spare_ids_available()
    }

    pub fn unsent_bytes(&self) -> usize {
        self.session.unsent_bytes()
    }
}
