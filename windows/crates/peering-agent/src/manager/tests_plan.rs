//! Approving a plan with edits allowed for the turn, against a scripted Claude process.

use super::AgentSessionManager;
use crate::claude_adapter::fake::{lock, push_lines, shared_script, ScriptedLauncher, SharedScript};
use peering_wire::agent::{AgentEvent, AgentPermissionMode, AgentRequest, AgentStreamPayload};
use serde_json::{json, Value};

const TEXT_TURN: &str = include_str!("../../tests/fixtures/claude/text_turn.jsonl");
const PLAN_ASK: &str = r#"{"type":"control_request","request_id":"plan-ask","request":{"subtype":"can_use_tool","tool_name":"ExitPlanMode","input":{"plan":"Step one"},"tool_use_id":"toolu_plan"}}"#;
#[cfg(windows)]
const WORK_DIR: &str = "C:\\work\\project";
#[cfg(not(windows))]
const WORK_DIR: &str = "/work/project";

struct Chat {
    manager: AgentSessionManager<ScriptedLauncher>,
    script: SharedScript,
    id: String,
    confirmed: usize,
}

impl Chat {
    /// A chat that went from `before` into plan mode and now asks for its plan to be approved.
    fn with_a_plan_waiting(before: AgentPermissionMode) -> Self {
        let script = shared_script();
        let mut manager = AgentSessionManager::new(ScriptedLauncher::new(&script));
        let events = manager.handle(AgentRequest::Start { agent_id: "claude".to_owned(), directory: Some(WORK_DIR.to_owned()) });
        let [AgentEvent::Created { session }] = events.as_slice() else { panic!("{events:?}") };
        let id = session.id.clone();
        let mut chat = Self { manager, script, id, confirmed: 0 };
        for mode in [before, AgentPermissionMode::Plan] {
            chat.manager.handle(AgentRequest::SetPermissionMode { session_id: chat.id.clone(), mode });
            chat.confirm_modes();
        }
        chat.manager.handle(AgentRequest::Prompt { session_id: chat.id.clone(), text: "plan it".to_owned() });
        push_lines(&chat.script, &[PLAN_ASK]);
        chat.manager.poll();
        chat
    }

    fn approve(&mut self, accept_edits_for_turn: bool) -> Vec<AgentEvent> {
        self.manager.handle(AgentRequest::ApprovePlan {
            session_id: self.id.clone(),
            approval_id: "plan-ask".to_owned(),
            accept_edits_for_turn,
        })
    }

    fn asked_modes(&self) -> Vec<(String, String)> {
        let lines = lock(&self.script).written.clone();
        lines
            .iter()
            .filter_map(|line| serde_json::from_str::<Value>(line).ok())
            .filter(|line| line["request"]["subtype"] == "set_permission_mode")
            .map(|line| (line["request_id"].as_str().unwrap_or("").to_owned(), line["request"]["mode"].as_str().unwrap_or("").to_owned()))
            .collect()
    }

    /// The CLI accepts every mode change it was asked for and has not answered yet. Returns the mode it ends in.
    fn confirm_modes(&mut self) -> Option<AgentPermissionMode> {
        let asked = self.asked_modes();
        for (request_id, _) in &asked[self.confirmed..] {
            push_lines(&self.script, &[json!({"type": "control_response", "response": {"subtype": "success", "request_id": request_id, "response": {}}}).to_string()]);
        }
        self.confirmed = asked.len();
        self.manager.poll();
        self.mode()
    }

    fn mode(&mut self) -> Option<AgentPermissionMode> {
        match self.manager.handle(AgentRequest::List {}).first() {
            Some(AgentEvent::Snapshot { sessions }) => sessions[0].permission_mode,
            other => panic!("{other:?}"),
        }
    }

    fn finish_turn(&mut self) {
        push_lines(&self.script, &TEXT_TURN.lines().collect::<Vec<_>>());
        self.manager.poll();
    }
}

#[test]
fn edits_are_allowed_for_the_turn_and_the_mode_before_the_plan_returns_after_it() {
    let mut chat = Chat::with_a_plan_waiting(AgentPermissionMode::Manual);
    let events = chat.approve(true);
    assert!(matches!(&events[..], [AgentEvent::Stream { event, .. }] if matches!(event.payload, AgentStreamPayload::ApprovalResolved { .. })));
    assert_eq!(chat.confirm_modes(), Some(AgentPermissionMode::AcceptEdits));
    chat.finish_turn();
    assert_eq!(chat.confirm_modes(), Some(AgentPermissionMode::Manual));
}

#[test]
fn a_plan_approved_without_edits_goes_back_to_the_mode_before_it() {
    let mut chat = Chat::with_a_plan_waiting(AgentPermissionMode::Manual);
    chat.approve(false);
    assert_eq!(chat.confirm_modes(), Some(AgentPermissionMode::Manual));
}

#[test]
fn a_chat_that_ran_freely_before_the_plan_is_not_narrowed_to_edits() {
    let mut chat = Chat::with_a_plan_waiting(AgentPermissionMode::Auto);
    chat.approve(true);
    assert_eq!(chat.confirm_modes(), Some(AgentPermissionMode::Auto));
}

#[test]
fn the_mode_returns_before_the_next_queued_message_is_given() {
    let mut chat = Chat::with_a_plan_waiting(AgentPermissionMode::Manual);
    chat.approve(true);
    chat.confirm_modes();
    chat.manager.handle(AgentRequest::Queue { session_id: chat.id.clone(), text: "next".to_owned() });
    chat.finish_turn();
    let written = lock(&chat.script).written.clone();
    let given = written.iter().position(|line| line.contains("next")).expect("the message was given");
    let returned = written.iter().rposition(|line| line.contains("set_permission_mode")).expect("the mode was put back");
    assert!(returned < given, "{written:?}");
}

#[test]
fn a_chat_that_ends_mid_turn_does_not_keep_the_edits_it_was_lent() {
    let mut chat = Chat::with_a_plan_waiting(AgentPermissionMode::Manual);
    chat.approve(true);
    chat.confirm_modes();
    lock(&chat.script).closed = true;
    let events = chat.manager.poll();
    assert!(events.contains(&AgentEvent::PermissionModeChanged { session_id: chat.id.clone(), mode: AgentPermissionMode::Manual }));
}

#[test]
fn a_plan_that_is_no_longer_waiting_is_not_approved_twice() {
    let mut chat = Chat::with_a_plan_waiting(AgentPermissionMode::Manual);
    chat.approve(true);
    let sent = lock(&chat.script).written.len();
    assert!(chat.approve(true).is_empty());
    assert_eq!(lock(&chat.script).written.len(), sent);
}
