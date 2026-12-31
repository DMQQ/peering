mod support;

use peering_wire::agent::{AgentEvent, AgentRequest, AgentStreamPayload};
use peering_wire::framing::MessageKind;
use support::*;

async fn ask(phone: &mut Phone, request: &AgentRequest) {
    phone.send_json(MessageKind::AgentRequest, request).await;
}

/// An absolute folder where the host runs: the host refuses a path that is not absolute there.
#[cfg(windows)]
const HOME_FOLDER: &str = "C:\\Users";
#[cfg(not(windows))]
const HOME_FOLDER: &str = "/C:/Users";

async fn next_event(phone: &mut Phone) -> AgentEvent {
    decode_json(&phone.next_of(MessageKind::AgentEvent).await)
}

#[test]
fn a_chat_survives_its_phone_reconnecting() {
    run(async {
        let harness = harness();
        let mut first = paired_phone(&harness.runtime).await;
        ask(&mut first, &AgentRequest::Start { agent_id: "claude".to_owned(), directory: Some(HOME_FOLDER.to_owned()) }).await;
        let AgentEvent::Created { session } = next_event(&mut first).await else { panic!("a created chat") };
        drop(first);

        let mut second = reconnected_phone(&harness.runtime).await;
        ask(&mut second, &AgentRequest::List {}).await;
        let AgentEvent::Snapshot { sessions } = next_event(&mut second).await else { panic!("a snapshot") };
        assert_eq!(sessions.iter().map(|chat| chat.id.as_str()).collect::<Vec<_>>(), [session.id.as_str()]);
    });
}

/// The agent CLI is not installed where the tests run, so the chat's process ends on the host's first look at it.
#[test]
fn a_queued_message_runs_and_the_next_one_waits_until_the_chat_ends() {
    run(async {
        let harness = harness();
        let mut phone = paired_phone(&harness.runtime).await;
        ask(&mut phone, &AgentRequest::Start { agent_id: "claude".to_owned(), directory: Some(HOME_FOLDER.to_owned()) }).await;
        let AgentEvent::Created { session } = next_event(&mut phone).await else { panic!("a created chat") };
        for text in ["first", "second"] {
            ask(&mut phone, &AgentRequest::Queue { session_id: session.id.clone(), text: text.to_owned() }).await;
        }
        assert!(phone.sync_seeing(MessageKind::AgentEvent).await, "the host answered the messages");
        harness.runtime.pump_agents();
        let mut said = Vec::new();
        let mut queues = Vec::new();
        while queues.last().is_none_or(|waiting: &Vec<String>| !waiting.is_empty()) {
            match next_event(&mut phone).await {
                AgentEvent::Stream { event, .. } => {
                    if let AgentStreamPayload::UserPrompt { text } = event.payload {
                        said.push(text);
                    }
                }
                AgentEvent::QueueChanged { prompts, .. } => queues.push(prompts),
                _ => {}
            }
        }
        assert_eq!(said, ["first"]);
        assert_eq!(queues, [vec!["second".to_owned()], Vec::new()]);
    });
}

#[test]
fn browsing_a_folder_that_is_not_there_answers_with_a_failure() {
    run(async {
        let harness = harness();
        let mut phone = paired_phone(&harness.runtime).await;
        ask(&mut phone, &AgentRequest::Browse { path: Some("/Z:/missing".to_owned()) }).await;
        assert!(matches!(next_event(&mut phone).await, AgentEvent::BrowseFailure { .. }));
    });
}

#[test]
fn browsing_a_reserved_device_name_is_refused() {
    run(async {
        let harness = harness();
        let mut phone = paired_phone(&harness.runtime).await;
        ask(&mut phone, &AgentRequest::Browse { path: Some("/C:/nul".to_owned()) }).await;
        assert!(matches!(next_event(&mut phone).await, AgentEvent::BrowseFailure { .. }));
    });
}
