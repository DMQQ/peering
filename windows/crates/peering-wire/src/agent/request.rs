//! Requests a client sends for an agent chat session.

use super::routine::AgentRoutine;
use super::session::AgentPermissionMode;
use super::tool::AgentApprovalDecision;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", rename_all_fields = "camelCase")]
pub enum AgentRequest {
    List {},
    History {
        #[serde(rename = "sessionID")]
        session_id: String,
        since: u64,
    },
    Start {
        #[serde(rename = "agentID")]
        agent_id: String,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        directory: Option<String>,
    },
    Prompt {
        #[serde(rename = "sessionID")]
        session_id: String,
        text: String,
    },
    Approval {
        #[serde(rename = "sessionID")]
        session_id: String,
        #[serde(rename = "approvalID")]
        approval_id: String,
        decision: AgentApprovalDecision,
    },
    Interrupt {
        #[serde(rename = "sessionID")]
        session_id: String,
    },
    SetModel {
        #[serde(rename = "sessionID")]
        session_id: String,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        model: Option<String>,
    },
    SetPermissionMode {
        #[serde(rename = "sessionID")]
        session_id: String,
        mode: AgentPermissionMode,
    },
    Close {
        #[serde(rename = "sessionID")]
        session_id: String,
    },
    Browse {
        #[serde(default, skip_serializing_if = "Option::is_none")]
        path: Option<String>,
    },
    Changes {
        #[serde(rename = "sessionID")]
        session_id: String,
    },
    Commit {
        #[serde(rename = "sessionID")]
        session_id: String,
        paths: Vec<String>,
        message: String,
    },
    Push {
        #[serde(rename = "sessionID")]
        session_id: String,
    },
    ListResumable {},
    Resume {
        #[serde(rename = "agentID")]
        agent_id: String,
        #[serde(rename = "cliSessionID")]
        cli_session_id: String,
    },
    Pause {
        #[serde(rename = "sessionID")]
        session_id: String,
    },
    /// A message for the chat: sent at once when it is idle, otherwise held by the host and sent when the turn ends.
    Queue {
        #[serde(rename = "sessionID")]
        session_id: String,
        text: String,
    },
    /// Takes a waiting message back. `text` is what the phone saw at `index`, since the queue may have shifted since.
    Unqueue {
        #[serde(rename = "sessionID")]
        session_id: String,
        index: i64,
        text: String,
    },
    /// Allows a plan; with `accept_edits_for_turn` edits then go through unasked until the turn ends.
    ApprovePlan {
        #[serde(rename = "sessionID")]
        session_id: String,
        #[serde(rename = "approvalID")]
        approval_id: String,
        accept_edits_for_turn: bool,
    },
    /// Every routine this client made, answered with `AgentEvent::Routines`.
    ListRoutines {},
    /// Adds the routine, or replaces the one with its id.
    SaveRoutine {
        #[serde(rename = "_0")]
        routine: AgentRoutine,
    },
    DeleteRoutine { id: String },
    RunRoutineNow { id: String },
}
