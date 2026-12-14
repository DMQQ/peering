//! The listener's clocks and the end of a connection: what is due next, handshakes dropped past their deadline, removal.

use std::time::{Duration, Instant};

use super::{ConnectionKey, Event, Listener, PortId};

impl Listener {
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

    pub(super) fn remove(&mut self, key: ConnectionKey, reason: Option<String>) {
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
