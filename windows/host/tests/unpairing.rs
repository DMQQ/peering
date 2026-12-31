mod support;

use peering_core::ports::secret_store::SecretStore;
use peering_host::runtime::RuntimeCommand;
use peering_wire::agent::{AgentEvent, AgentPermissionMode, AgentRequest, AgentRoutine, AgentRoutineSchedule};
use peering_wire::framing::{Frame, MessageKind};
use peering_wire::terminal::{TerminalEvent, TerminalRequest};
use support::*;

/// An absolute folder where the host runs: the host refuses a path that is not absolute there.
#[cfg(windows)]
const FOLDER: &str = "C:\\Users";
#[cfg(not(windows))]
const FOLDER: &str = "/C:/Users";

fn routine() -> AgentRoutine {
    AgentRoutine {
        id: "11111111-2222-4333-8444-555555555555".to_owned(),
        name: "Review".to_owned(),
        agent_id: "claude".to_owned(),
        directory: FOLDER.to_owned(),
        prompt: "Review".to_owned(),
        schedule: AgentRoutineSchedule::Every { minutes: 60 },
        permission_mode: AgentPermissionMode::Plan,
        is_enabled: true,
        stop_after_minutes: None,
        notifies_when_done: None,
        last_run: None,
        next_run_at: None,
    }
}

async fn ask_agent(phone: &mut Phone, request: AgentRequest) -> AgentEvent {
    phone.send_json(MessageKind::AgentRequest, &request).await;
    decode_json(&phone.next_of(MessageKind::AgentEvent).await)
}

/// Leaves a shell, a chat, a routine and a push token behind for the phone.
async fn leave_work(phone: &mut Phone) {
    phone.send_json(MessageKind::TerminalRequest, &TerminalRequest::Create {}).await;
    phone.next_of(MessageKind::TerminalEvent).await;
    phone.send_json(MessageKind::TerminalRequest, &TerminalRequest::RegisterPushToken { token: vec![7, 8] }).await;
    let started = ask_agent(phone, AgentRequest::Start { agent_id: "claude".to_owned(), directory: Some(FOLDER.to_owned()) }).await;
    assert!(matches!(started, AgentEvent::Created { .. }));
    let saved = ask_agent(phone, AgentRequest::SaveRoutine { routine: routine() }).await;
    assert!(matches!(saved, AgentEvent::Routines { routines } if routines.len() == 1));
}

fn stored_tokens(harness: &Harness) -> String {
    let bytes = harness.secrets.read("pushTokens").expect("the store reads").expect("tokens were stored");
    String::from_utf8(bytes).expect("JSON text")
}

/// The same phone pairs again and finds nothing of what it left.
async fn assert_nothing_is_left(harness: &Harness) {
    assert!(harness.runtime.snapshot().devices.is_empty());
    assert!(harness.shells.shell(0).state().killed);
    assert_eq!(stored_tokens(harness), "{}");
    let mut phone = paired_phone(&harness.runtime).await;
    phone.send_json(MessageKind::TerminalRequest, &TerminalRequest::List {}).await;
    let shells: TerminalEvent = decode_json(&phone.next_of(MessageKind::TerminalEvent).await);
    assert_eq!(shells, TerminalEvent::Snapshot { terminals: Vec::new() });
    assert_eq!(ask_agent(&mut phone, AgentRequest::List {}).await, AgentEvent::Snapshot { sessions: Vec::new() });
    assert_eq!(ask_agent(&mut phone, AgentRequest::ListRoutines {}).await, AgentEvent::Routines { routines: Vec::new() });
}

#[test]
fn forgetting_a_phone_ends_the_work_it_left_and_its_push_token() {
    run_paused(async {
        let harness = harness();
        let mut phone = paired_phone(&harness.runtime).await;
        leave_work(&mut phone).await;
        assert!(stored_tokens(&harness).contains("0708"));
        harness.runtime.start_pump();

        assert!(harness.runtime.handle().send(RuntimeCommand::Forget(CLIENT_ID.to_owned())));
        while phone.try_next().await.is_some() {}

        assert_nothing_is_left(&harness).await;
    });
}

#[test]
fn a_pairing_that_cannot_be_removed_keeps_the_phones_work() {
    run_paused(async {
        let harness = harness();
        let mut phone = paired_phone(&harness.runtime).await;
        leave_work(&mut phone).await;
        harness.runtime.start_pump();
        harness.secrets.set_fail_writes(true);

        assert!(harness.runtime.handle().send(RuntimeCommand::Forget(CLIENT_ID.to_owned())));
        while phone.try_next().await.is_some() {}

        assert_eq!(harness.runtime.snapshot().devices.len(), 1);
        assert!(!harness.shells.shell(0).state().killed);
    });
}

#[test]
fn a_phone_that_asks_to_be_forgotten_is_unpaired_and_let_go() {
    run_paused(async {
        let harness = harness();
        drop(paired_phone(&harness.runtime).await);
        assert_eq!(paired_server_hello(&harness.runtime).await.unpairs_on_request, Some(true));
        let mut phone = reconnected_phone(&harness.runtime).await;
        leave_work(&mut phone).await;

        phone.send(Frame::empty(MessageKind::Unpair)).await;
        phone.send(Frame::empty(MessageKind::Goodbye)).await;
        while phone.try_next().await.is_some() {}

        assert_nothing_is_left(&harness).await;
    });
}
