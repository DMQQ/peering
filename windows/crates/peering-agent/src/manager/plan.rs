//! Approving a plan, with edits allowed for the rest of the turn when the person asked for that.

use super::session::ManagedSession;
use super::{no_chat, AgentSessionManager};
use crate::claude_adapter::ProcessLauncher;
use peering_wire::agent::{AgentApprovalDecision, AgentEvent, AgentPermissionMode, AgentStreamPayload};

impl<L: ProcessLauncher> AgentSessionManager<L> {
    pub(super) fn approve_plan(&mut self, id: &str, approval_id: &str, accept_edits_for_turn: bool) -> Vec<AgentEvent> {
        let Some(session) = self.sessions.get_mut(id) else {
            return vec![no_chat(id)];
        };
        if !session.pending_approvals.contains(approval_id) {
            return Vec::new();
        }
        let lent = session.mode_before_plan.take().filter(|before| accept_edits_for_turn && session.can_lend_edits(*before));
        let events = self.approval(id, approval_id, &AgentApprovalDecision::Allow {});
        // After the allow, so it lands after the mode the adapter restores on leaving plan mode.
        if let (Some(before), Some(session)) = (lent, self.sessions.get_mut(id)) {
            session.mode_after_turn = Some(before);
            session.adapter.set_permission_mode(AgentPermissionMode::AcceptEdits);
        }
        events
    }
}

impl ManagedSession {
    /// Edits are lent only over a mode that asks for them, which is also the mode to put back.
    fn can_lend_edits(&self, before: AgentPermissionMode) -> bool {
        self.adapter.permission_modes().contains(&AgentPermissionMode::AcceptEdits)
            && !matches!(before, AgentPermissionMode::AcceptEdits | AgentPermissionMode::Auto)
    }

    /// Records one thing the CLI said, and what follows from a turn or a process that ended.
    pub(super) fn apply(&mut self, payload: AgentStreamPayload) -> Vec<AgentEvent> {
        let turn_over = matches!(payload, AgentStreamPayload::TurnFinished { .. });
        let chat_over = matches!(payload, AgentStreamPayload::Failure { .. } | AgentStreamPayload::SessionExited { .. });
        let mut events = vec![self.record(payload)];
        if turn_over || chat_over {
            self.return_lent_mode();
        }
        if chat_over {
            events.extend(self.drop_queue());
        }
        events
    }

    /// Before the next message goes out, which must not start with edits nobody allowed it.
    fn return_lent_mode(&mut self) {
        let Some(mode) = self.mode_after_turn.take() else {
            return;
        };
        if self.adapter.is_running() {
            self.adapter.set_permission_mode(mode);
        } else {
            self.adapter.assume_permission_mode(mode);
        }
    }
}
