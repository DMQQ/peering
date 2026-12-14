//! One QUIC connection, sans-IO: the owner moves packets and calls the timer. Mirrors `QuicConnection.swift`.

use std::net::SocketAddr;
use std::time::{Duration, Instant};

use boring::rand::rand_bytes;
use quiche::ConnectionId;

/// A packet quiche wants sent, and when: quiche paces a burst over the round trip by giving each packet a send time.
#[derive(Debug)]
pub struct Packet {
    pub bytes: Vec<u8>,
    pub from: SocketAddr,
    pub to: SocketAddr,
    pub at: Instant,
}

#[derive(Debug)]
pub struct StreamRead {
    pub stream: u64,
    pub bytes: Vec<u8>,
}

#[derive(Debug, thiserror::Error)]
pub enum ConnectionError {
    #[error("the connection could not be created: {0}")]
    Create(quiche::Error),
    #[error("the system's random source failed")]
    Random,
}

/// What quiche made of one received datagram.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Receipt {
    /// quiche returned an error: not this connection's, or a first packet that is not a valid Initial.
    Refused,
    /// quiche returned success but counted no packet. It drops anything it cannot parse or decrypt that way, so a forged
    /// packet carrying a real id lands here, as does a stateless reset.
    Unread,
    /// A packet that decrypted and was processed.
    Taken,
}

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

pub struct Connection {
    inner: quiche::Connection,
    is_server: bool,
}

pub const CONNECTION_ID_LENGTH: usize = 16;

pub fn random_connection_id() -> Result<[u8; CONNECTION_ID_LENGTH], ConnectionError> {
    let mut id = [0u8; CONNECTION_ID_LENGTH];
    rand_bytes(&mut id).map_err(|_| ConnectionError::Random)?;
    Ok(id)
}

impl Connection {
    /// The phone's end.
    pub fn connect(local: SocketAddr, peer: SocketAddr, config: &mut quiche::Config) -> Result<Self, ConnectionError> {
        let scid = random_connection_id()?;
        let inner = quiche::connect(None, &ConnectionId::from_ref(&scid), local, peer, config).map_err(ConnectionError::Create)?;
        Ok(Self { inner, is_server: false })
    }

    /// The host's end, for a connection whose first packet came from `peer` with `original_destination` as its destination id.
    pub fn accept(
        source_id: [u8; CONNECTION_ID_LENGTH],
        original_destination: Option<&[u8]>,
        local: SocketAddr,
        peer: SocketAddr,
        config: &mut quiche::Config,
    ) -> Result<Self, ConnectionError> {
        let odcid = original_destination.map(ConnectionId::from_ref);
        let inner = quiche::accept(&ConnectionId::from_ref(&source_id), odcid.as_ref(), local, peer, config)
            .map_err(ConnectionError::Create)?;
        Ok(Self { inner, is_server: true })
    }

    pub fn is_server(&self) -> bool {
        self.is_server
    }

    pub fn is_established(&self) -> bool {
        self.inner.is_established()
    }

    pub fn is_closed(&self) -> bool {
        self.inner.is_closed()
    }

    /// The peer closed it, or it timed out: nothing more will arrive and nothing needs answering.
    pub fn is_ended(&self) -> bool {
        self.inner.is_closed() || self.inner.is_draining()
    }

    /// This end queued a close. Once its packet is out the connection has nothing left to do.
    pub fn closed_locally(&self) -> bool {
        self.inner.local_error().is_some()
    }

    pub fn source_id(&self) -> Vec<u8> {
        self.inner.source_id().to_vec()
    }

    /// Every id this end answers to, including the spares issued for path changes.
    pub fn source_ids(&self) -> Vec<Vec<u8>> {
        self.inner.source_ids().map(|id| id.to_vec()).collect()
    }

    /// Feeds one received packet in. The packet is decrypted in place.
    pub fn receive(&mut self, packet: &mut [u8], from: SocketAddr, to: SocketAddr) -> Result<usize, quiche::Error> {
        self.inner.recv(packet, quiche::RecvInfo { from, to })
    }

    /// Like [`Self::receive`], and says what quiche made of the datagram. Ids in a packet header are readable by anyone on the
    /// path, so only [`Receipt::Taken`] shows the peer is there: a forged packet carrying a real id is dropped without an error.
    pub fn receive_counted(&mut self, packet: &mut [u8], from: SocketAddr, to: SocketAddr) -> Receipt {
        let before = self.inner.stats().recv;
        if self.receive(packet, from, to).is_err() {
            return Receipt::Refused;
        }
        if self.inner.stats().recv > before {
            Receipt::Taken
        } else {
            Receipt::Unread
        }
    }

    /// The next packet to send, or `None` when there is nothing to send.
    pub fn poll_send(&mut self) -> Option<Packet> {
        let mut out = vec![0u8; crate::config::MAX_UDP_PAYLOAD];
        match self.inner.send(&mut out) {
            Ok((length, info)) => {
                out.truncate(length);
                Some(Packet { bytes: out, from: info.from, to: info.to, at: info.at })
            }
            Err(_) => None,
        }
    }

    pub fn timeout(&self) -> Option<Duration> {
        self.inner.timeout()
    }

    pub fn on_timeout(&mut self) {
        self.inner.on_timeout();
    }

    /// Queues `bytes` on `stream` and returns how many quiche took. It takes new data only up to the congestion window and
    /// the stream's flow control, so less than all (even none) means the rest must be offered again later.
    pub fn send_on_stream(&mut self, stream: u64, bytes: &[u8]) -> usize {
        self.inner.stream_send(stream, bytes, false).unwrap_or(0)
    }

    /// quiche refuses a priority for a stream its first write has not created, so call this after one.
    pub fn set_priority(&mut self, stream: u64, urgency: u8, incremental: bool) -> bool {
        self.inner.stream_priority(stream, urgency, incremental).is_ok()
    }

    pub fn read_streams(&mut self) -> Vec<StreamRead> {
        let readable: Vec<u64> = self.inner.readable().collect();
        let mut reads = Vec::new();
        let mut buffer = vec![0u8; 64 * 1024];
        for stream in readable {
            let mut bytes = Vec::new();
            while let Ok((length, _fin)) = self.inner.stream_recv(stream, &mut buffer) {
                bytes.extend_from_slice(&buffer[..length]);
            }
            if !bytes.is_empty() {
                reads.push(StreamRead { stream, bytes });
            }
        }
        reads
    }

    /// False when the datagram could not be queued (too large, or the queue is full); it is dropped, as a lost one would be.
    pub fn send_datagram(&mut self, bytes: &[u8]) -> bool {
        self.inner.dgram_send(bytes).is_ok()
    }

    pub fn max_datagram_payload(&self) -> Option<usize> {
        self.inner.dgram_max_writable_len()
    }

    /// Datagram bytes queued and not yet sent: how far a sender is running ahead of the path.
    pub fn datagram_backlog_bytes(&self) -> usize {
        self.inner.dgram_send_queue_byte_size()
    }

    pub fn read_datagrams(&mut self) -> Vec<Vec<u8>> {
        let mut datagrams = Vec::new();
        while let Ok(datagram) = self.inner.dgram_recv_vec() {
            datagrams.push(datagram);
        }
        datagrams
    }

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

    /// The peer's certificate, DER, once the handshake has shown it. The caller checks it against its pin.
    pub fn peer_certificate(&self) -> Option<Vec<u8>> {
        self.inner.peer_cert().map(<[u8]>::to_vec)
    }

    /// Queues the close. Send what is already buffered first: once a close is queued quiche emits only that, and a frame
    /// still in its buffer (the phone's goodbye before it leaves) is lost.
    pub fn close(&mut self, reason: &str) {
        let _ = self.inner.close(true, 0, reason.as_bytes());
    }

    /// Why the connection ended, when the peer or quiche said.
    pub fn close_reason(&self) -> Option<String> {
        let error = self.inner.peer_error().or_else(|| self.inner.local_error())?;
        Some(String::from_utf8_lossy(&error.reason).into_owned())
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
