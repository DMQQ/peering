//! Quitting: what the phones hold is lifted first, then their connections are closed. No goodbye frame, on purpose: after
//! "host stopped" a phone stops retrying, and an update or a relaunch is back in seconds. It has its own task and not a
//! window command, because those wait for the video pass, which a stuck encoder can hold.

use std::sync::mpsc::Sender;

use peering_net::quic::QuicCloser;
use tokio::sync::mpsc::{UnboundedReceiver, UnboundedSender};

use super::shared::{HostState, Shared};

/// Each request carries the sender that says it is done.
pub(super) type QuitSender = UnboundedSender<Sender<()>>;
pub(super) type QuitRequests = UnboundedReceiver<Sender<()>>;

impl HostState {
    /// A connection whose session is gone is closed at its next frame, so nothing a phone still sends can press a key again.
    fn end_sessions_for_quit(&mut self) {
        self.hosting = false;
        self.sessions.clear();
        let transform = self.active_transform();
        self.hold.release_everything(&transform, &mut self.input);
    }
}

/// TCP connections need no closing here: the system closes them with the process, and the phone hears of it at once.
pub(super) async fn serve_quits(shared: Shared, mut requests: QuitRequests, connections: QuicCloser) {
    while let Some(done) = requests.recv().await {
        shared.lock().end_sessions_for_quit();
        connections.close_all().await;
        // The one who asked may have given up waiting.
        let _ = done.send(());
    }
}
