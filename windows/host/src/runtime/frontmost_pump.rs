//! Tells the phones which program is in front on the PC, so a phone can suggest actions for it. The decisions are the core's
//! `FrontmostTracker`; this looks once a second while a phone is connected, as the Mac's watcher polls.

use std::sync::Arc;
use std::time::Duration;

use peering_core::ports::foreground::{ForegroundSource, ForegroundWindow};
use peering_wire::file_offer::FrontmostApp;
use tokio::task::{spawn_local, JoinHandle};
use tokio::time::interval;

use super::idle_rest::rest_while_idle;
use super::shared::{HostState, Shared};
use super::video::{deliver, Outgoing};

const POLL_INTERVAL: Duration = Duration::from_secs(1);

impl HostState {
    /// Takes the window just read. A change goes to each phone that follows the program in front. With no such phone
    /// connected nothing is kept, so the next one to connect is told whatever is in front then.
    pub fn pump_frontmost(&mut self, window: Option<ForegroundWindow>) -> Vec<Outgoing> {
        if !self.sessions.values().any(|slot| slot.reads_frontmost_app) {
            self.frontmost.reset();
            return Vec::new();
        }
        let Some(frame) = self.frontmost.look(window).as_ref().and_then(FrontmostApp::frame) else {
            return Vec::new();
        };
        self.sessions
            .values()
            .filter(|slot| slot.reads_frontmost_app)
            .map(|slot| Outgoing { to: slot.outbound.clone(), frame: frame.clone() })
            .collect()
    }
}

/// The source to read, or `None` while no phone that follows the program in front is connected, when reading would be for nobody.
pub(super) fn wanted_source(shared: &Shared) -> Option<Arc<dyn ForegroundSource>> {
    let state = shared.lock();
    state.sessions.values().any(|slot| slot.reads_frontmost_app).then(|| state.foreground.clone())
}

async fn run(shared: Shared) {
    let mut ticks = interval(POLL_INTERVAL);
    loop {
        ticks.tick().await;
        rest_while_idle(&shared, &mut ticks).await;
        // The reads are system calls about another program's window, so they run off the thread that serves the phones.
        let window = match wanted_source(&shared) {
            Some(source) => tokio::task::spawn_blocking(move || source.window()).await.ok().flatten(),
            None => None,
        };
        deliver(shared.lock().pump_frontmost(window));
    }
}

pub fn spawn_pump(shared: Shared) -> JoinHandle<()> {
    spawn_local(run(shared))
}

#[cfg(test)]
mod tests {
    use peering_wire::framing::MessageKind;

    use super::super::shared::SessionSlot;
    use super::super::test_support::slot;

    use super::*;

    fn notepad() -> ForegroundWindow {
        ForegroundWindow { application: "Notepad".to_owned(), program: "notepad.exe".to_owned(), title: String::new(), own_program: false }
    }

    fn following(name: &str) -> SessionSlot {
        SessionSlot { reads_frontmost_app: true, ..slot(name) }
    }

    #[test]
    fn with_no_following_phone_connected_nothing_is_sent_or_kept() {
        let runtime = super::super::test_support::runtime();
        let mut state = runtime.shared.lock();
        assert!(state.pump_frontmost(Some(notepad())).is_empty());
        state.sessions.insert(1, slot("older phone"));
        assert!(state.pump_frontmost(Some(notepad())).is_empty());
        assert_eq!(state.frontmost.current(), None);
    }

    #[test]
    fn only_a_phone_that_follows_the_program_in_front_is_sent_it() {
        let runtime = super::super::test_support::runtime();
        let mut state = runtime.shared.lock();
        state.sessions.insert(1, following("follower"));
        state.sessions.insert(2, slot("older phone"));
        let sent = state.pump_frontmost(Some(notepad()));
        assert_eq!(sent.len(), 1);
        assert_eq!(sent[0].frame.kind, MessageKind::FrontmostApp);
        assert!(state.pump_frontmost(Some(notepad())).is_empty(), "an unchanged program is not repeated");
    }

    #[test]
    fn the_source_is_read_only_while_some_phone_follows() {
        let runtime = super::super::test_support::runtime();
        assert!(wanted_source(&runtime.shared).is_none());
        runtime.shared.lock().sessions.insert(1, slot("older phone"));
        assert!(wanted_source(&runtime.shared).is_none());
        runtime.shared.lock().sessions.insert(2, following("follower"));
        assert!(wanted_source(&runtime.shared).is_some());
    }
}
