//! One UDP port serving any number of QUIC connections, sans-IO: the owner feeds it datagrams and sends what it hands back.
//! A packet goes to the connection whose ids include its destination id; an Initial for an unknown id opens a new one.
//! Relay allocations are extra routes feeding the same table, so a phone whose session began on the LAN can move it through
//! the relay and arrive on the connection it already has. Mirrors `QuicListener.swift`.

use std::collections::{HashMap, HashSet, VecDeque};
use std::net::{IpAddr, SocketAddr};
use std::time::Instant;

use peering_wire::framing::{Frame, MAX_FRAME_LENGTH, UNPROVEN_PEER_FRAME_LIMIT};

use crate::config::{ConfigError, Identity};
use crate::connection::{random_connection_id, Connection, Packet, CONNECTION_ID_LENGTH};
use crate::direct_probe;
use crate::session::Session;

mod arrival;
mod readings;
mod relay;
mod timers;
mod types;

pub use relay::{RelayRoute, RELAY_ARRIVAL_WINDOW, RELAY_DISUSE_LIMIT, RELAY_REFRESH_INTERVAL};
pub use types::{ConnectionKey, Event, Limits, PortId, Transmit};
use relay::RelayPort;
use types::Source;

struct Entry {
    session: Session,
    source: Source,
    address: IpAddr,
    opened_via: Option<RelayRoute>,
    /// The relay port each peer address was last heard through; an address absent here is answered from the listener's own socket.
    reply_via: HashMap<SocketAddr, PortId>,
    opened: Instant,
    ids: HashSet<Vec<u8>>,
    announced_established: bool,
    attached: bool,
    held: Vec<Frame>,
    held_bytes: usize,
}

pub struct Listener {
    config: quiche::Config,
    local: SocketAddr,
    limits: Limits,
    entries: HashMap<ConnectionKey, Entry>,
    by_id: HashMap<Vec<u8>, ConnectionKey>,
    next_key: ConnectionKey,
    events: VecDeque<Event>,
    ports: HashMap<PortId, RelayPort>,
    next_port: PortId,
    /// Datagrams that belong to no connection and wait to be sent: bare-token binds and answers to direct probes.
    unconnected: VecDeque<Transmit>,
}

impl Listener {
    pub fn new(identity: &Identity, local: SocketAddr, limits: Limits) -> Result<Self, ConfigError> {
        Ok(Self {
            config: identity.quic_config()?,
            local,
            limits,
            entries: HashMap::new(),
            by_id: HashMap::new(),
            next_key: 1,
            events: VecDeque::new(),
            ports: HashMap::new(),
            next_port: 1,
            unconnected: VecDeque::new(),
        })
    }

    pub fn half_open_count(&self) -> usize {
        self.entries.values().filter(|entry| !entry.session.connection.is_established()).count()
    }

    pub fn connection_count(&self) -> usize {
        self.entries.len()
    }

    pub fn drain_events(&mut self) -> Vec<Event> {
        self.events.drain(..).collect()
    }

    /// Feeds one datagram in. Anything that is not QUIC, or is for a connection that does not exist and is not an Initial, is dropped.
    /// `via` is the relay port the datagram arrived on, `None` for the listener's own socket. A relay's datagram arrives with
    /// its token already stripped.
    pub fn receive(&mut self, packet: &mut [u8], from: SocketAddr, via: Option<PortId>, now: Instant) {
        if let Some(answer) = direct_probe::reply(packet) {
            self.answer_probe(answer.to_vec(), from, via, now);
            return;
        }
        let Ok(header) = quiche::Header::from_slice(packet, CONNECTION_ID_LENGTH) else { return };
        let destination = header.dcid.to_vec();
        let existing = self.by_id.get(&destination).copied();
        let key = match existing {
            Some(key) => key,
            None if header.ty == quiche::Type::Initial => match self.accept(from, via, &destination, now) {
                Some(key) => key,
                None => return,
            },
            None => return,
        };
        let Some(entry) = self.entries.get_mut(&key) else { return };
        // Every path is fed as arriving on the listener's own address: quiche keys paths by both addresses, and which socket
        // carried a packet is this type's business, kept in `reply_via`.
        let receipt = entry.session.connection.receive_counted(packet, from, self.local);
        match arrival::decide(existing.is_some(), receipt) {
            arrival::Arrival::Drop => self.remove(key, None),
            arrival::Arrival::Serve => self.serve(key),
            arrival::Arrival::NoteAndServe => {
                self.note_arrival(key, from, via, existing.is_some(), now);
                self.serve(key);
            }
        }
    }

    /// A probe asks about a direct address, so one that came through a relay port says nothing worth answering.
    fn answer_probe(&mut self, bytes: Vec<u8>, to: SocketAddr, via: Option<PortId>, now: Instant) {
        if via.is_none() {
            self.unconnected.push_back(Transmit { key: None, via, to, bytes, at: now });
        }
    }

    fn accept(&mut self, from: SocketAddr, via: Option<PortId>, original_destination: &[u8], now: Instant) -> Option<ConnectionKey> {
        let source = via.map_or(Source::Address(from.ip()), Source::Port);
        let half_open = self.half_open_count();
        let from_source = self.entries.values().filter(|entry| !entry.session.connection.is_established() && entry.source == source).count();
        if half_open >= self.limits.half_open || from_source >= self.limits.half_open_per_source {
            return None;
        }
        let source_id = random_connection_id().ok()?;
        let connection = Connection::accept(source_id, None, self.local, from, &mut self.config).ok()?;
        let mut session = Session::new(connection);
        // A peer that has proved nothing makes the host buffer a few hundred bytes a frame, not the 16 MiB a stream may declare.
        session.set_frame_limit(UNPROVEN_PEER_FRAME_LIMIT);
        let key = self.next_key;
        self.next_key += 1;
        // A client that has not yet heard from us repeats its Initial to the id it first chose; the entry answers to that too, or each repeat would open another connection.
        let mut ids = HashSet::from([original_destination.to_vec()]);
        ids.insert(source_id.to_vec());
        for id in &ids {
            self.by_id.insert(id.clone(), key);
        }
        self.entries.insert(
            key,
            Entry {
                session,
                source,
                address: from.ip(),
                opened_via: via.and_then(|port| self.ports.get(&port)).map(|port| port.route),
                reply_via: HashMap::new(),
                opened: now, ids, announced_established: false, attached: false, held: Vec::new(), held_bytes: 0 },
        );
        self.events.push_back(Event::Opened { key, from, via });
        Some(key)
    }

    /// Reads what the connection received, announces its handshake, picks up ids it issued and removes it once closed.
    fn serve(&mut self, key: ConnectionKey) {
        let Some(entry) = self.entries.get_mut(&key) else { return };
        if entry.session.connection.is_established() && !entry.announced_established {
            entry.announced_established = true;
            let peer_certificate = entry.session.connection.peer_certificate();
            self.events.push_back(Event::Established { key, peer_certificate, relay: entry.opened_via });
        }
        let frames = match entry.session.take_frames() {
            Ok(frames) => frames,
            Err(_) => {
                entry.session.connection.close("unreadable stream");
                Vec::new()
            }
        };
        if !frames.is_empty() {
            if entry.attached {
                self.events.push_back(Event::Frames { key, frames });
            } else {
                entry.held_bytes += frames.iter().map(|frame| frame.payload.len()).sum::<usize>();
                entry.held.extend(frames);
                if entry.held.len() > self.limits.held_frames || entry.held_bytes > self.limits.held_bytes {
                    entry.session.connection.close("too much before the hello");
                }
            }
        }
        entry.session.write_unsent();
        for id in entry.session.connection.source_ids() {
            if entry.ids.insert(id.clone()) {
                self.by_id.insert(id, key);
            }
        }
        if entry.session.connection.is_ended() {
            let reason = entry.session.connection.close_reason();
            self.remove(key, reason);
        }
    }

    /// Hands over what arrived before anything listened, and delivers frames as they come from now on.
    pub fn attach(&mut self, key: ConnectionKey) {
        let Some(entry) = self.entries.get_mut(&key) else { return };
        entry.attached = true;
        if !entry.held.is_empty() {
            let frames = std::mem::take(&mut entry.held);
            entry.held_bytes = 0;
            self.events.push_back(Event::Frames { key, frames });
        }
    }

    /// Lets the connection's streams carry large frames, once the peer has proved who it is.
    pub fn lift_frame_limit(&mut self, key: ConnectionKey) {
        if let Some(entry) = self.entries.get_mut(&key) {
            entry.session.set_frame_limit(MAX_FRAME_LENGTH);
        }
    }

    /// Queues a frame for the connection. False when it does not exist or a datagram could not be queued.
    pub fn send(&mut self, key: ConnectionKey, frame: &Frame) -> bool {
        self.entries.get_mut(&key).is_some_and(|entry| entry.session.send(frame))
    }

    /// Queues the close. Packets already waiting are sent first by the caller's next `poll_transmit` loop only if it drains
    /// before calling this: see `Connection::close`.
    pub fn close(&mut self, key: ConnectionKey, reason: &str) {
        if let Some(entry) = self.entries.get_mut(&key) {
            entry.session.connection.close(reason);
        }
    }

    pub fn set_parity_group(&mut self, key: ConnectionKey, group: usize) {
        if let Some(entry) = self.entries.get_mut(&key) {
            entry.session.parity_group = group;
        }
    }

    /// The next datagram to send: what belongs to no connection first, then any connection's packet.
    pub fn poll_transmit(&mut self) -> Option<Transmit> {
        if let Some(unconnected) = self.unconnected.pop_front() {
            return Some(unconnected);
        }
        let keys: Vec<ConnectionKey> = self.entries.keys().copied().collect();
        for key in keys {
            let Some(entry) = self.entries.get_mut(&key) else { continue };
            entry.session.write_unsent();
            if let Some(packet) = entry.session.connection.poll_send() {
                return Some(self.address_packet(key, packet));
            }
            // This end's close has gone out; late packets from the peer need no answer.
            if self.entries.get(&key).is_some_and(|entry| entry.session.connection.closed_locally()) {
                let reason = self.entries.get(&key).and_then(|entry| entry.session.connection.close_reason());
                self.remove(key, reason);
            }
        }
        None
    }

    /// Replies go out through the socket the address was last heard on; to the relay they carry its token.
    fn address_packet(&self, key: ConnectionKey, packet: Packet) -> Transmit {
        let via = self.entries.get(&key).and_then(|entry| entry.reply_via.get(&packet.to)).copied();
        let route = via.and_then(|port| self.ports.get(&port)).map(|port| port.route);
        let bytes = match route {
            Some(route) if route.address == packet.to => [route.token.as_slice(), &packet.bytes].concat(),
            _ => packet.bytes,
        };
        Transmit { key: Some(key), via, to: packet.to, bytes, at: packet.at }
    }

}

#[cfg(test)]
#[path = "listener_tests.rs"]
mod tests;
