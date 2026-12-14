//! One UDP port serving any number of QUIC connections, sans-IO: the owner feeds it datagrams and sends what it hands back.
//! A packet goes to the connection whose ids include its destination id; an Initial for an unknown id opens a new one.
//! Relay allocations are extra routes feeding the same table, so a phone whose session began on the LAN can move it through
//! the relay and arrive on the connection it already has. Mirrors `QuicListener.swift`.

use std::collections::{HashMap, HashSet, VecDeque};
use std::net::{IpAddr, SocketAddr};
use std::time::{Duration, Instant};

use peering_wire::framing::{Frame, MAX_FRAME_LENGTH, UNPROVEN_PEER_FRAME_LIMIT};

use crate::config::{ConfigError, Identity};
use crate::connection::{random_connection_id, Connection, Packet, Receipt, CONNECTION_ID_LENGTH};
use crate::session::Session;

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

pub type ConnectionKey = u64;
pub type PortId = u64;

/// A relay allocation: the relay's UDP address and this end's 16 byte token. The relay forwards a datagram by the token in
/// front of it and strips it, so the token goes on every packet sent there and never arrives on one.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct RelayRoute {
    pub address: SocketAddr,
    pub token: [u8; 16],
}

/// A relay port nobody arrived on within this is given up.
pub const RELAY_ARRIVAL_WINDOW: Duration = Duration::from_secs(30);
/// The relay forgets a route it has not heard from; a port in use repeats its bind this often.
pub const RELAY_REFRESH_INTERVAL: Duration = Duration::from_secs(10);
/// A port its connection has stopped using (it moved back to the LAN) is closed after this.
pub const RELAY_DISUSE_LIMIT: Duration = Duration::from_secs(120);

/// A datagram to send: through `via` when it is a relay port's socket, otherwise the listener's own. `key` is `None` for a
/// bare-token bind, which belongs to no connection. The token is already in front of `bytes` where the relay needs it.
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
enum Source {
    Address(IpAddr),
    Port(PortId),
}

struct RelayPort {
    route: RelayRoute,
    opened: Instant,
    owner: Option<ConnectionKey>,
    last_heard: Option<Instant>,
    last_bound: Instant,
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
    /// Bare-token binds waiting to be sent.
    binds: VecDeque<Transmit>,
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
            binds: VecDeque::new(),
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
        if existing.is_none() && receipt != Receipt::Taken {
            self.remove(key, None);
            return;
        }
        // Only a packet quiche decrypted shows the peer at that address and route: junk and forgeries carry readable ids, and
        // learning from one would redirect replies or adopt a relay port. A refused or unread packet on a live connection may still
        // have closed it (an error, a stateless reset), so the connection is served either way.
        if receipt == Receipt::Taken {
            self.note_arrival(key, from, via, existing.is_some(), now);
        }
        self.serve(key);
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

    /// The next datagram to send: a bind first, then any connection's packet.
    pub fn poll_transmit(&mut self) -> Option<Transmit> {
        if let Some(bind) = self.binds.pop_front() {
            return Some(bind);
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

    /// Waits behind the relay as well: the allocation becomes one more route into the same connections. Sends the bare token
    /// so the relay knows where this end is and the phone's first packet has somewhere to go.
    pub fn attach_relay(&mut self, route: RelayRoute, now: Instant) -> PortId {
        let port = self.next_port;
        self.next_port += 1;
        self.ports.insert(port, RelayPort { route, opened: now, owner: None, last_heard: None, last_bound: now });
        self.bind(port);
        port
    }

    fn bind(&mut self, port: PortId) {
        let Some(relay) = self.ports.get(&port) else { return };
        self.binds.push_back(Transmit { key: None, via: Some(port), to: relay.route.address, bytes: relay.route.token.to_vec(), at: Instant::now() });
    }

    fn note_arrival(&mut self, key: ConnectionKey, from: SocketAddr, via: Option<PortId>, was_known: bool, now: Instant) {
        let Some(entry) = self.entries.get_mut(&key) else { return };
        let Some(port_id) = via else {
            entry.reply_via.remove(&from);
            return;
        };
        entry.reply_via.insert(from, port_id);
        let Some(port) = self.ports.get_mut(&port_id) else { return };
        port.last_heard = Some(now);
        if port.owner.is_some() {
            return;
        }
        port.owner = Some(key);
        if was_known {
            let route = port.route;
            self.events.push_back(Event::RelayAdopted { key, route });
        }
    }

    /// How long until `handle_timeout` has something to do.
    pub fn next_timeout(&self, now: Instant) -> Option<Duration> {
        let connections = self.entries.values().filter_map(|entry| entry.session.connection.timeout());
        let deadlines = self
            .entries
            .values()
            .filter(|entry| !entry.session.connection.is_established())
            .map(|entry| (entry.opened + self.limits.handshake_deadline).saturating_duration_since(now));
        connections.chain(deadlines).min()
    }

    /// Runs quiche's timers and drops handshakes past their deadline.
    pub fn handle_timeout(&mut self, now: Instant) {
        self.tend_ports(now);
        let expired: Vec<ConnectionKey> = self
            .entries
            .iter()
            .filter(|(_, entry)| !entry.session.connection.is_established() && now.saturating_duration_since(entry.opened) > self.limits.handshake_deadline)
            .map(|(key, _)| *key)
            .collect();
        for key in expired {
            self.remove(key, Some("handshake not finished".to_owned()));
        }
        let keys: Vec<ConnectionKey> = self.entries.keys().copied().collect();
        for key in keys {
            if let Some(entry) = self.entries.get_mut(&key) {
                entry.session.connection.on_timeout();
            }
            self.serve(key);
        }
    }

    /// Keeps a port's relay route alive while its connection uses it, and closes ports nobody came to or that have fallen out of use.
    fn tend_ports(&mut self, now: Instant) {
        let mut close = Vec::new();
        let mut rebind = Vec::new();
        for (id, port) in &self.ports {
            if port.owner.is_none() {
                if now.saturating_duration_since(port.opened) > RELAY_ARRIVAL_WINDOW {
                    close.push(*id);
                }
                continue;
            }
            let idle = now.saturating_duration_since(port.last_heard.unwrap_or(port.opened));
            if idle > RELAY_DISUSE_LIMIT {
                close.push(*id);
            } else if idle < RELAY_REFRESH_INTERVAL * 2 && now.saturating_duration_since(port.last_bound) >= RELAY_REFRESH_INTERVAL {
                rebind.push(*id);
            }
        }
        for id in rebind {
            if let Some(port) = self.ports.get_mut(&id) {
                port.last_bound = now;
            }
            self.bind(id);
        }
        for id in close {
            self.close_port(id);
        }
    }

    fn close_port(&mut self, id: PortId) {
        if self.ports.remove(&id).is_some() {
            for entry in self.entries.values_mut() {
                entry.reply_via.retain(|_, via| *via != id);
            }
            self.events.push_back(Event::PortClosed { port: id });
        }
    }

    fn remove(&mut self, key: ConnectionKey, reason: Option<String>) {
        let owned: Vec<PortId> = self.ports.iter().filter(|(_, port)| port.owner == Some(key)).map(|(id, _)| *id).collect();
        for id in owned {
            self.close_port(id);
        }
        let Some(entry) = self.entries.remove(&key) else { return };
        for id in &entry.ids {
            if self.by_id.get(id) == Some(&key) {
                self.by_id.remove(id);
            }
        }
        self.events.push_back(Event::Closed { key, reason });
    }

    /// Closes every connection, for a host that is switching off.
    pub fn close_all(&mut self, reason: &str) {
        for entry in self.entries.values_mut() {
            entry.session.connection.close(reason);
        }
    }
}

#[cfg(test)]
#[path = "listener_tests.rs"]
mod tests;
