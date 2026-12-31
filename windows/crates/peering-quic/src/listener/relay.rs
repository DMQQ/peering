//! A relay allocation's ports: attaching one, binding it, learning which connection arrives on it, and giving up a port
//! nobody uses.

use std::net::SocketAddr;
use std::time::{Duration, Instant};

use super::{ConnectionKey, Event, Listener, PortId, Transmit};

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

pub(super) struct RelayPort {
    pub(super) route: RelayRoute,
    pub(super) opened: Instant,
    pub(super) owner: Option<ConnectionKey>,
    pub(super) last_heard: Option<Instant>,
    pub(super) last_bound: Instant,
}

impl Listener {
    /// Waits behind the relay as well: the allocation becomes one more route into the same connections. Sends the bare token
    /// so the relay knows where this end is and the phone's first packet has somewhere to go.
    pub fn attach_relay(&mut self, route: RelayRoute, now: Instant) -> PortId {
        let port = self.next_port;
        self.next_port += 1;
        self.ports.insert(port, RelayPort { route, opened: now, owner: None, last_heard: None, last_bound: now });
        self.bind(port);
        port
    }

    pub(super) fn bind(&mut self, port: PortId) {
        let Some(relay) = self.ports.get(&port) else { return };
        self.unconnected.push_back(Transmit { key: None, via: Some(port), to: relay.route.address, bytes: relay.route.token.to_vec(), at: Instant::now() });
    }

    pub(super) fn note_arrival(&mut self, key: ConnectionKey, from: SocketAddr, via: Option<PortId>, was_known: bool, now: Instant) {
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

    /// Keeps a port's relay route alive while its connection uses it, and closes ports nobody came to or that have fallen out of use.
    pub(super) fn tend_ports(&mut self, now: Instant) {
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

    pub(super) fn close_port(&mut self, id: PortId) {
        if self.ports.remove(&id).is_some() {
            for entry in self.entries.values_mut() {
                entry.reply_via.retain(|_, via| *via != id);
            }
            self.events.push_back(Event::PortClosed { port: id });
        }
    }
}
