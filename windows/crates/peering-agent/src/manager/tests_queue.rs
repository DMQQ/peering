//! Messages queued behind a turn, against a scripted Claude process.

use super::AgentSessionManager;
use crate::claude_adapter::fake::{lock, push_lines, shared_script, ScriptedLauncher, SharedScript};
use peering_wire::agent::{AgentEvent, AgentRequest, AgentSessionState, AgentStreamPayload};
use serde_json::Value;

const TEXT_TURN: &str = include_str!("../../tests/fixtures/claude/text_turn.jsonl");
#[cfg(windows)]
const WORK_DIR: &str = "C:\\work\\project";
#[cfg(not(windows))]
const WORK_DIR: &str = "/work/project";

struct Chat {
    manager: AgentSessionManager<ScriptedLauncher>,
    script: SharedScript,
    id: String,
}

impl Chat {
    fn new() -> Self {
        let script = shared_script();
        let mut manager = AgentSessionManager::new(ScriptedLauncher::new(&script));
        let events = manager.handle(AgentRequest::Start { agent_id: "claude".to_owned(), directory: Some(WORK_DIR.to_owned()) });
        let [AgentEvent::Created { session }] = events.as_slice() else { panic!("{events:?}") };
        let id = session.id.clone();
        Self { manager, script, id }
    }

    fn queue(&mut self, text: &str) -> Vec<AgentEvent> {
        self.manager.handle(AgentRequest::Queue { session_id: self.id.clone(), text: text.to_owned() })
    }

    fn unqueue(&mut self, index: i64, text: &str) -> Vec<AgentEvent> {
        self.manager.handle(AgentRequest::Unqueue { session_id: self.id.clone(), index, text: text.to_owned() })
    }

    fn finish_turn(&mut self) -> Vec<AgentEvent> {
        push_lines(&self.script, &TEXT_TURN.lines().collect::<Vec<_>>());
        self.manager.poll()
    }

    fn waiting(&self, prompts: &[&str]) -> AgentEvent {
        AgentEvent::QueueChanged { session_id: self.id.clone(), prompts: prompts.iter().map(|text| (*text).to_owned()).collect() }
    }

    /// The prompts the CLI was given, in order.
    fn given(&self) -> Vec<String> {
        let lines = lock(&self.script).written.clone();
        lines
            .iter()
            .filter_map(|line| serde_json::from_str::<Value>(line).ok())
            .filter_map(|line| line["message"]["content"].as_str().map(str::to_owned))
            .collect()
    }
}

fn said(events: &[AgentEvent]) -> Vec<&str> {
    events
        .iter()
        .filter_map(|event| match event {
            AgentEvent::Stream { event, .. } => match &event.payload {
                AgentStreamPayload::UserPrompt { text } | AgentStreamPayload::Notice { text } => Some(text.as_str()),
                _ => None,
            },
            _ => None,
        })
        .collect()
}

#[test]
fn a_message_queued_for_an_idle_chat_runs_at_once() {
    let mut chat = Chat::new();
    let events = chat.queue("first");
    assert_eq!(said(&events), ["first"]);
    assert_eq!(chat.given(), ["first"]);
}

#[test]
fn messages_behind_a_turn_wait_and_go_out_one_turn_at_a_time_in_order() {
    let mut chat = Chat::new();
    chat.queue("first");
    assert_eq!(chat.queue("second"), [chat.waiting(&["second"])]);
    assert_eq!(chat.queue("third"), [chat.waiting(&["second", "third"])]);
    assert_eq!(chat.given(), ["first"]);

    let events = chat.finish_turn();
    assert!(events.contains(&chat.waiting(&["third"])));
    assert_eq!(said(&events), ["second"]);
    assert_eq!(chat.given(), ["first", "second"]);

    let events = chat.finish_turn();
    assert!(events.contains(&chat.waiting(&[])));
    assert_eq!(chat.given(), ["first", "second", "third"]);
    assert_eq!(said(&chat.finish_turn()), Vec::<&str>::new());
}

#[test]
fn a_message_taken_back_never_runs_even_when_the_queue_has_shifted() {
    let mut chat = Chat::new();
    for text in ["first", "second", "third", "fourth"] {
        chat.queue(text);
    }
    chat.finish_turn();
    // The phone still saw "fourth" at 2, before "second" went out.
    assert_eq!(chat.unqueue(2, "fourth"), [chat.waiting(&["third"])]);
    assert_eq!(chat.unqueue(0, "second"), [chat.waiting(&["third"])]);
}

#[test]
fn a_blank_message_is_not_queued() {
    let mut chat = Chat::new();
    chat.queue("first");
    assert!(chat.queue(" \n").is_empty());
}

#[test]
fn the_fifty_first_waiting_message_is_refused() {
    let mut chat = Chat::new();
    chat.queue("first");
    for number in 0..50 {
        assert!(matches!(chat.queue(&number.to_string())[..], [AgentEvent::QueueChanged { .. }]));
    }
    let id = chat.id.clone();
    assert_eq!(
        chat.queue("one more"),
        [AgentEvent::Failed { session_id: Some(id), message: "Too many messages are waiting in this chat.".to_owned() }]
    );
}

#[test]
fn a_chat_whose_process_ends_drops_the_queue_and_says_how_much_was_not_sent() {
    let mut chat = Chat::new();
    for text in ["first", "second", "third"] {
        chat.queue(text);
    }
    lock(&chat.script).closed = true;
    let events = chat.manager.poll();
    assert!(events.contains(&chat.waiting(&[])));
    assert_eq!(said(&events), ["2 queued message(s) were not sent because the chat stopped."]);
    assert_eq!(chat.given(), ["first"]);
}

#[test]
fn a_process_that_finishes_its_turn_and_exits_is_not_given_the_next_message() {
    let mut chat = Chat::new();
    chat.queue("first");
    chat.queue("second");
    lock(&chat.script).closed = true;
    chat.finish_turn();
    assert_eq!(chat.given(), ["first"]);
    assert_eq!(lock(&chat.script).launches.len(), 1);
}

#[test]
fn a_closed_chat_sends_nothing_of_what_waited() {
    let mut chat = Chat::new();
    chat.queue("first");
    chat.queue("second");
    chat.manager.handle(AgentRequest::Close { session_id: chat.id.clone() });
    chat.finish_turn();
    assert_eq!(chat.given(), ["first"]);
    let id = chat.id.clone();
    assert_eq!(
        chat.queue("third"),
        [AgentEvent::Failed { session_id: Some(id), message: "That chat is no longer here.".to_owned() }]
    );
}

#[test]
fn a_phone_that_lists_its_chats_is_told_what_waits_in_them() {
    let mut chat = Chat::new();
    chat.queue("first");
    chat.queue("second");
    let listed = chat.manager.handle(AgentRequest::List {});
    assert!(matches!(listed[0], AgentEvent::Snapshot { .. }));
    assert_eq!(listed[1..], [chat.waiting(&["second"])]);
}

#[test]
fn a_poll_in_which_no_turn_ended_takes_nothing_from_the_queue() {
    let mut chat = Chat::new();
    let session = chat.manager.sessions.get_mut(&chat.id).expect("the chat that was started");
    session.queue.submit("waiting", AgentSessionState::Working);

    assert_eq!(chat.manager.poll(), []);

    let listed = chat.manager.handle(AgentRequest::List {});
    assert_eq!(listed[1..], [chat.waiting(&["waiting"])]);
}
