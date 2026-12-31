//! What the window and the tray hold of the runtime: its last snapshot, a way to send it commands, and quitting.

use std::sync::mpsc::Sender;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use super::control::{HostSnapshot, RuntimeCommand};
use super::lock::lock_ignoring_poison;
use super::quit::QuitSender;

/// The UI's end of the channel. Clone it freely; it can be used from any thread.
#[derive(Clone)]
pub struct HostHandle {
    published: Arc<Mutex<HostSnapshot>>,
    commands: Sender<RuntimeCommand>,
    wake: Arc<tokio::sync::Notify>,
    quits: QuitSender,
}

impl HostHandle {
    pub(super) fn new(
        published: Arc<Mutex<HostSnapshot>>,
        commands: Sender<RuntimeCommand>,
        wake: Arc<tokio::sync::Notify>,
        quits: QuitSender,
    ) -> Self {
        Self { published, commands, wake, quits }
    }

    /// Lifts what the phones hold and closes their connections, for a process about to exit. Blocks until that is done, or
    /// for `limit` when the runtime is stuck; returns at once when it has already stopped.
    pub fn end_sessions_for_quit(&self, limit: Duration) {
        let (done, finished) = std::sync::mpsc::channel();
        if self.quits.send(done).is_ok() {
            // Late or never, the process exits all the same.
            let _ = finished.recv_timeout(limit);
        }
    }

    pub fn snapshot(&self) -> HostSnapshot {
        lock_ignoring_poison(&self.published).clone()
    }

    /// Records that the runtime ended, so the window says why instead of showing its last healthy snapshot.
    pub fn report_stopped(&self, reason: String) {
        let mut published = lock_ignoring_poison(&self.published);
        published.hosting = false;
        published.connected_clients = 0;
        published.stopped = Some(reason);
    }

    /// False once the runtime has stopped and no longer reads commands.
    pub fn send(&self, command: RuntimeCommand) -> bool {
        let sent = self.commands.send(command).is_ok();
        self.wake.notify_one();
        sent
    }
}
