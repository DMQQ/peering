use std::collections::HashMap;
use std::hash::Hash;

use peering_wire::source::CaptureCatalog;

/// What each session has already been sent. A session that has not received the catalogue gets it, whatever the others
/// were sent, so one client never suppresses the picker for another.
#[derive(Debug)]
pub struct SessionCatalogue<K> {
    delivered: HashMap<K, CaptureCatalog>,
}

impl<K: Eq + Hash> Default for SessionCatalogue<K> {
    fn default() -> Self {
        Self { delivered: HashMap::new() }
    }
}

impl<K: Eq + Hash + Clone> SessionCatalogue<K> {
    pub fn new() -> Self {
        Self::default()
    }

    /// The catalogue to send this session, or None when it already holds exactly this one. Recording the send happens here,
    /// so a caller that gets Some must send it.
    pub fn due(&mut self, session: &K, catalog: &CaptureCatalog) -> Option<CaptureCatalog> {
        if self.delivered.get(session) == Some(catalog) {
            return None;
        }
        self.delivered.insert(session.clone(), catalog.clone());
        Some(catalog.clone())
    }

    /// Drops what was recorded for a session that has ended, so its key is not held forever.
    pub fn forget(&mut self, session: &K) {
        self.delivered.remove(session);
    }
}
