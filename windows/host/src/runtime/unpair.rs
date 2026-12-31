//! Forgetting a phone, asked for in the window or by the phone itself. Its shells, chats and routines go with the pairing: a
//! phone that lost its trust must not leave work running that only it could see or stop.

use peering_core::ports::input::InputSink;
use peering_core::session::slots::sessions_of_client;
use peering_core::video::intent::VideoIntent;

use super::diagnostics;
use super::shared::HostState;

impl HostState {
    /// A pairing that could not be removed keeps the phone's work, since the phone is still trusted and will be back for it.
    pub(super) fn unpair(&mut self, client_id: &str) {
        let removed = self.pairing.revoke(client_id);
        self.end_client_sessions(client_id);
        if !removed {
            diagnostics::log("the paired phone could not be removed from the list");
            return;
        }
        // Routines first, so none starts a chat behind the deletion.
        self.routines.delete_routines_of(client_id);
        self.agents.delete_chats_of(client_id);
        if let Some(token) = self.terminals.registered_push_token(client_id) {
            self.notifications.drop_for(&token);
        }
        if !self.terminals.forget_client(client_id) {
            diagnostics::log("the push token of a forgotten phone could not be removed");
        }
    }

    /// Ends every session of a client that was removed: a pin revoked under a live session would otherwise leave the
    /// phone its picture and its input. Each connection notices its slot is gone and closes.
    fn end_client_sessions(&mut self, client_id: &str) {
        let siblings = self.sessions.iter().map(|(id, slot)| (*id, slot.client_id.as_str()));
        for id in sessions_of_client(siblings, client_id) {
            self.sessions.remove(&id);
            self.pictures.forget_session(id);
        }
        self.video.request(VideoIntent::Detach(client_id.to_owned()));
        self.video.request(VideoIntent::StopWhenIdle);
        self.refresh_bitrate_ceiling();
        self.input.release_all();
        if !self.terminals.disconnect(client_id) {
            super::diagnostics::last_seen_unsaved();
        }
        self.refresh_keep_awake();
    }
}

#[cfg(test)]
mod tests {
    use peering_core::video::intent::VideoIntent;
    use peering_wire::relay_messages::RelayClientMessage;
    use peering_wire::terminal::TerminalRequest;

    use super::super::test_support::{runtime, slot};

    fn alert_for(device_token: &str) -> RelayClientMessage {
        RelayClientMessage::NotifyDevice {
            device_token: device_token.to_owned(),
            title: String::new(),
            body: String::new(),
            source: None,
            category: None,
            session_id: None,
            approval_id: None,
        }
    }

    #[test]
    fn a_forgotten_phone_is_not_sent_the_notifications_still_waiting_for_the_relay() {
        let runtime = runtime();
        let mut state = runtime.shared.lock();
        for (client, token) in [("gone", 1), ("kept", 2)] {
            state.terminals.handle(client, &TerminalRequest::RegisterPushToken { token: vec![token] });
        }
        state.notifications.hold(alert_for("01"));
        state.notifications.hold(alert_for("02"));

        state.unpair("gone");

        assert_eq!(state.notifications.next(), Some(alert_for("02")));
        assert_eq!(state.terminals.registered_push_token("gone"), None);
    }

    #[test]
    fn a_ceiling_set_by_a_session_that_left_is_lifted_when_it_is_removed() {
        let runtime = runtime();
        let mut state = runtime.shared.lock();
        state.sessions.insert(1, slot("gone"));
        state.video.request(VideoIntent::SetBitrateCeiling(Some(1_500)));
        state.end_client_sessions("gone");
        assert_eq!(state.video.bitrate_ceiling_kbps(), None);
    }
}
