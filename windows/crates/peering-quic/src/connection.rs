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

mod path;

pub use path::{PathEvent, PathSample};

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

}
