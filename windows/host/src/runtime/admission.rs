//! One phone at a time: who may join while another is connected, and ending the sessions a newcomer displaces.

use std::collections::BTreeSet;
use std::sync::Arc;

use peering_core::ports::clock::Clock;
use peering_core::session::deps::Admission;
use peering_core::session::single_device::{decide, is_ended_by, Decision, Peer};
use peering_core::video::intent::VideoIntent;

use super::diagnostics;
use super::shared::{HostState, SessionSlot, Shared};

/// Asked by a connection's session at the phone's hello, while no lock is held.
pub(super) struct SingleDeviceAdmission {
    pub(super) shared: Shared,
    pub(super) clock: Arc<dyn Clock>,
}

impl Admission for SingleDeviceAdmission {
    fn admit(&self, client_id: &str, takes_over: bool) -> Option<BTreeSet<String>> {
        let now = self.clock.now_seconds();
        let sessions: Vec<Peer> = self.shared.lock().sessions.values().map(|slot| peer_of(slot, now)).collect();
        match decide(client_id, &sessions, takes_over) {
            Decision::Admit { evicting } => Some(evicting),
            Decision::Refuse => {
                diagnostics::log("turned away a second device while another is connected");
                None
            }
        }
    }
}

fn peer_of(slot: &SessionSlot, now: f64) -> Peer {
    Peer { client_id: slot.client_id.clone(), silence_seconds: now - slot.last_heard, in_background: slot.background }
}

impl HostState {
    /// Ends the sessions the newcomer displaces, now that it is authorised and holds a slot of its own. Each connection
    /// notices its slot is gone and closes.
    pub(super) fn end_displaced_sessions(&mut self, newcomer: u64, client_id: &str, evicting: &BTreeSet<String>, now: f64) {
        let ended: Vec<u64> = self
            .sessions
            .iter()
            .filter(|(id, slot)| **id != newcomer && is_ended_by(client_id, evicting, &peer_of(slot, now)))
            .map(|(id, _)| *id)
            .collect();
        let transform = self.active_transform();
        for id in ended {
            self.sessions.remove(&id);
            self.pictures.forget_session(id);
            self.hold.release_session(id, &transform, &mut self.input);
        }
        for rival in evicting {
            self.video.request(VideoIntent::Detach(rival.clone()));
            if !self.terminals.disconnect(rival) {
                diagnostics::last_seen_unsaved();
            }
        }
        self.refresh_bitrate_ceiling();
    }
}
