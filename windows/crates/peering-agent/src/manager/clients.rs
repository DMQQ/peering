//! One agent manager per client, kept for the life of the host. A phone that reconnects finds its chats and the CLIs
//! behind them still running, as it does on the Mac.

use std::collections::BTreeMap;
use std::path::PathBuf;

use peering_wire::agent::{AgentEvent, AgentRequest, AgentRoutine};

use super::AgentSessionManager;
use crate::claude_adapter::ProcessLauncher;
use crate::routines::{ChatStatus, RoutineChats};

pub struct ClientAgents<L: ProcessLauncher> {
    managers: BTreeMap<String, AgentSessionManager<L>>,
    new_launcher: Box<dyn FnMut() -> L>,
    codex_home: Option<PathBuf>,
}

impl<L: ProcessLauncher> ClientAgents<L> {
    pub fn new(new_launcher: impl FnMut() -> L + 'static) -> Self {
        Self { managers: BTreeMap::new(), new_launcher: Box::new(new_launcher), codex_home: None }
    }

    /// Where Codex keeps its thread logs and model list, handed to every manager made after this.
    pub fn with_codex_home(mut self, codex_home: PathBuf) -> Self {
        self.codex_home = Some(codex_home);
        self
    }

    /// The events `request` produces for `client_id`, starting that client's manager on first use.
    pub fn handle(&mut self, client_id: &str, request: AgentRequest) -> Vec<AgentEvent> {
        self.manager_of(client_id).handle(request)
    }

    fn manager_of(&mut self, client_id: &str) -> &mut AgentSessionManager<L> {
        let launcher = &mut self.new_launcher;
        let codex_home = &self.codex_home;
        self.managers.entry(client_id.to_owned()).or_insert_with(|| {
            let mut manager = AgentSessionManager::new(launcher());
            if let Some(home) = codex_home {
                manager.set_codex_home(home.clone());
            }
            manager
        })
    }

    /// Whether a finished turn of one of `client_id`'s chats is pushed whatever the phone is doing: `Some(true)` always,
    /// `Some(false)` never, `None` by the phone's own presence.
    pub fn finish_alert_of(&self, client_id: &str, session_id: &str) -> Option<bool> {
        self.managers.get(client_id)?.finish_alert_of(session_id)
    }

    /// The folder of one of `client_id`'s chats; `None` for a chat that is not theirs or is gone.
    pub fn directory_of(&self, client_id: &str, session_id: &str) -> Option<String> {
        self.managers.get(client_id)?.directory_of(session_id).map(str::to_owned)
    }

    /// Ends the chats of a phone that is no longer paired, and the CLIs behind them.
    pub fn delete_chats_of(&mut self, client_id: &str) {
        if let Some(mut manager) = self.managers.remove(client_id) {
            manager.close_all();
        }
    }

    /// What every client's CLIs printed since the last poll, each event with the client it belongs to.
    pub fn poll(&mut self) -> Vec<(String, AgentEvent)> {
        let mut events = Vec::new();
        for (client_id, manager) in &mut self.managers {
            events.extend(manager.poll().into_iter().map(|event| (client_id.clone(), event)));
        }
        events
    }
}

impl<L: ProcessLauncher> RoutineChats for ClientAgents<L> {
    fn start_routine_chat(&mut self, client_id: &str, routine: &AgentRoutine) -> Result<(String, Vec<AgentEvent>), String> {
        self.manager_of(client_id).start_routine_chat(routine)
    }

    fn routine_chat_status(&self, client_id: &str, session_id: &str) -> ChatStatus {
        match self.managers.get(client_id) {
            Some(manager) => manager.routine_chat_status(session_id),
            None => ChatStatus { state: None, finished_ok: None },
        }
    }

    fn interrupt_routine_chat(&mut self, client_id: &str, session_id: &str) {
        self.manager_of(client_id).handle(AgentRequest::Interrupt { session_id: session_id.to_owned() });
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::claude_adapter::fake::{lock, shared_script, ScriptedLauncher};
    use peering_wire::agent::AgentSessionInfo;

    /// An absolute folder on either platform: the host refuses a path that is not absolute where it runs.
    #[cfg(windows)]
    const WORK_DIR: &str = "C:\\work\\project";
    #[cfg(not(windows))]
    const WORK_DIR: &str = "/work/project";

    fn agents() -> ClientAgents<ScriptedLauncher> {
        let script = shared_script();
        ClientAgents::new(move || ScriptedLauncher::new(&script))
    }

    fn start(agents: &mut ClientAgents<ScriptedLauncher>, client: &str) -> String {
        let events = agents.handle(
            client,
            AgentRequest::Start { agent_id: "claude".to_owned(), directory: Some(WORK_DIR.to_owned()) },
        );
        let [AgentEvent::Created { session }] = events.as_slice() else {
            panic!("expected created, got {events:?}");
        };
        session.id.clone()
    }

    fn listed(agents: &mut ClientAgents<ScriptedLauncher>, client: &str) -> Vec<AgentSessionInfo> {
        match agents.handle(client, AgentRequest::List {}).as_slice() {
            [AgentEvent::Snapshot { sessions }] => sessions.clone(),
            other => panic!("expected a snapshot, got {other:?}"),
        }
    }

    #[test]
    fn a_client_that_asks_again_finds_the_chat_it_started() {
        let mut agents = agents();
        let id = start(&mut agents, "phone-a");
        let sessions = listed(&mut agents, "phone-a");
        assert_eq!(sessions.len(), 1);
        assert_eq!(sessions[0].id, id);
    }

    #[test]
    fn one_clients_chats_are_not_listed_to_another() {
        let mut agents = agents();
        start(&mut agents, "phone-a");
        assert!(listed(&mut agents, "phone-b").is_empty());
    }

    #[test]
    fn a_chats_folder_is_found_only_by_the_client_that_owns_it() {
        let mut agents = agents();
        let id = start(&mut agents, "phone-a");
        assert_eq!(agents.directory_of("phone-a", &id).as_deref(), Some(WORK_DIR));
        assert_eq!(agents.directory_of("phone-b", &id), None);
        assert_eq!(agents.directory_of("phone-a", "gone"), None);
    }

    #[test]
    fn deleting_a_clients_chats_ends_their_processes_and_leaves_the_others() {
        let script = shared_script();
        let launched = script.clone();
        let mut agents = ClientAgents::new(move || ScriptedLauncher::new(&launched));
        let id = start(&mut agents, "phone-a");
        agents.handle("phone-a", AgentRequest::Prompt { session_id: id, text: "work".to_owned() });
        start(&mut agents, "phone-b");
        assert!(!lock(&script).killed);

        agents.delete_chats_of("phone-a");

        assert!(lock(&script).killed);
        assert!(listed(&mut agents, "phone-a").is_empty());
        assert_eq!(listed(&mut agents, "phone-b").len(), 1);
    }

    #[test]
    fn each_client_numbers_its_own_chats() {
        let mut agents = agents();
        assert_eq!(start(&mut agents, "phone-a"), start(&mut agents, "phone-b"));
    }

    #[test]
    fn a_poll_with_nothing_running_yields_no_events() {
        let mut agents = agents();
        assert!(agents.poll().is_empty());
        start(&mut agents, "phone-a");
        assert!(agents.poll().iter().all(|(client, _)| client == "phone-a"));
    }
}
