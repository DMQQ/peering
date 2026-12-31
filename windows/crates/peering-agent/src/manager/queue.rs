//! Messages held behind a running turn. They are held here and not on the phone, so the next one goes out when the turn
//! ends whether or not the phone is still connected. In memory only, like the chats themselves.

use super::session::ManagedSession;
use super::{failed, no_chat, AgentSessionManager};
use crate::claude_adapter::ProcessLauncher;
use crate::prompt_queue::{Release, Submission};
use peering_wire::agent::{AgentEvent, AgentStreamPayload};

const QUEUE_LIMIT: usize = 50;
const QUEUE_FULL: &str = "Too many messages are waiting in this chat.";

impl<L: ProcessLauncher> AgentSessionManager<L> {
    /// Every chat, then the queue of each that has one, for a phone that was away while it changed.
    pub(super) fn list(&self) -> Vec<AgentEvent> {
        let mut events = vec![AgentEvent::Snapshot { sessions: self.sessions.values().map(ManagedSession::info).collect() }];
        events.extend(self.sessions.values().filter(|session| !session.queue.prompts().is_empty()).map(ManagedSession::queue_changed));
        events
    }

    pub(super) fn queue(&mut self, id: &str, text: &str) -> Vec<AgentEvent> {
        if let Some(refused) = self.unsendable(id, text) {
            return refused;
        }
        let Some(session) = self.sessions.get_mut(id) else {
            return vec![no_chat(id)];
        };
        if session.is_busy() && session.queue.prompts().len() >= QUEUE_LIMIT {
            return vec![failed(Some(id), QUEUE_FULL)];
        }
        match session.queue.submit(text, session.state) {
            Submission::Send => self.send_now(id, text),
            Submission::Queued => vec![session.queue_changed()],
        }
    }

    /// Answered with the queue as it is now, also when the message had already gone out.
    pub(super) fn unqueue(&mut self, id: &str, index: i64, text: &str) -> Vec<AgentEvent> {
        let Some(session) = self.sessions.get_mut(id) else {
            return Vec::new();
        };
        session.queue.remove(text, index);
        vec![session.queue_changed()]
    }
}

impl ManagedSession {
    pub(super) fn queue_changed(&self) -> AgentEvent {
        AgentEvent::QueueChanged { session_id: self.id.clone(), prompts: self.queue.prompts().to_vec() }
    }

    /// The next waiting message for a chat whose turn has ended, with the news that it left the queue.
    pub(super) fn release_next(&mut self) -> Option<(AgentEvent, String)> {
        match self.queue.release(self.state) {
            Release::Send(next) => Some((self.queue_changed(), next)),
            Release::Hold | Release::Dropped(_) => None,
        }
    }

    /// Throws away what waited for a chat that failed or ended, and says in the transcript that it never went.
    pub(super) fn drop_queue(&mut self) -> Vec<AgentEvent> {
        let Release::Dropped(count) = self.queue.release(self.state) else {
            return Vec::new();
        };
        let text = format!("{count} queued message(s) were not sent because the chat stopped.");
        vec![self.queue_changed(), self.record(AgentStreamPayload::Notice { text })]
    }
}
