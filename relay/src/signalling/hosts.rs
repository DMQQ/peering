//! The Macs that are currently registered, by device ID.

use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::Arc;

use tokio::sync::{mpsc, Mutex};
use tracing::warn;

use crate::device_bindings::{Binding, DeviceBindings};
use crate::protocol::ServerMessage;
use crate::redact::tag;

#[derive(Clone, Default)]
pub struct HostRegistry {
    inner: Arc<Mutex<HashMap<String, Host>>>,
    /// Who each device id belongs to. It outlives any entry, and every clone must share it: a copy
    /// that started empty would let a registration through on the connection holding it.
    bindings: Arc<DeviceBindings>,
}

struct Host {
    protocol_version: u16,
    /// Whether the registration proved the device key, as opposed to naming an id.
    proven: bool,
    /// The push channel for this Mac's signalling connection.
    tx: mpsc::Sender<ServerMessage>,
    /// Whether this Mac reads `SessionEnded`. See `ClientMessage::RegisterHost`.
    session_notices: bool,
}

/// A host's registration, cloned out so the lock is not held while a session is allocated.
pub(super) struct HostRef {
    pub(super) tx: mpsc::Sender<ServerMessage>,
    pub(super) protocol_version: u16,
    pub(super) proven: bool,
    pub(super) session_notices: bool,
}

impl HostRegistry {
    pub fn new() -> Self {
        Self::default()
    }

    /// The same registry, with device bindings that outlive the process. The failure is returned
    /// so `main` can say at startup which of the two it got.
    pub fn with_bindings(path: Option<PathBuf>, max_bindings: usize) -> (Self, Option<std::io::Error>) {
        let (bindings, failure) = DeviceBindings::with_limit(path, max_bindings);
        (Self { bindings: Arc::new(bindings), ..Self::default() }, failure)
    }

    /// Registers a Mac, if it is entitled to the id it is claiming. `proof` is the public key the
    /// registration proved control of, or `None`: an id nobody has proved is registered by anyone,
    /// and an id somebody has proved is registered only by that device.
    pub(super) async fn put(
        &self,
        device_id: &str,
        version: u16,
        tx: mpsc::Sender<ServerMessage>,
        proof: Option<&str>,
    ) -> Result<(), &'static str> {
        let mut inner = self.inner.lock().await;
        let held_live = inner.get(device_id).is_some_and(|host| !host.tx.is_closed() && !host.tx.same_channel(&tx));
        if held_live && proof.is_none() {
            return Err("that device id is online, and this registration does not prove it owns it");
        }
        if held_live && self.bindings.would_rebind(device_id, proof) {
            return Err("that device id is online under the key it proved, and this registration presents another");
        }
        match self.bindings.check_and_bind(device_id, proof) {
            Binding::Refused(reason) => return Err(reason),
            // Only reached while the old key is offline, so a stranger cannot displace a live Mac.
            // Refusing outright is what let a stranger take a Mac off the relay by arriving first.
            Binding::Rebound => {
                warn!(
                    device_id = %tag(device_id),
                    "this device id was bound to a different key and is now bound to this one"
                );
            }
            Binding::Bound | Binding::Matched => {}
        }

        inner.insert(
            device_id.to_string(),
            Host { protocol_version: version, proven: proof.is_some(), tx, session_notices: false },
        );
        Ok(())
    }

    /// Removes a registration only if this connection still owns it: a Mac that reconnects has its
    /// old socket close after the new one registered, and must not delete the new entry.
    pub(super) async fn remove_if_ours(&self, device_id: &str, tx: &mpsc::Sender<ServerMessage>) {
        let mut inner = self.inner.lock().await;
        if inner.get(device_id).is_some_and(|host| host.tx.same_channel(tx)) {
            inner.remove(device_id);
        }
    }

    /// A host whose connection has gone is not present even if its cleanup never ran.
    pub(super) async fn entry_for(&self, device_id: &str) -> Option<HostRef> {
        let mut inner = self.inner.lock().await;
        if inner.get(device_id).is_some_and(|host| host.tx.is_closed()) {
            inner.remove(device_id);
            return None;
        }
        inner.get(device_id).map(|host| HostRef {
            tx: host.tx.clone(),
            protocol_version: host.protocol_version,
            proven: host.proven,
            session_notices: host.session_notices,
        })
    }

    /// Records that the Mac holding `tx` reads `SessionEnded`. A no-op if the registration has moved on.
    pub(super) async fn allow_session_notices(&self, device_id: &str, tx: &mpsc::Sender<ServerMessage>) {
        let mut inner = self.inner.lock().await;
        if let Some(host) = inner.get_mut(device_id).filter(|host| host.tx.same_channel(tx)) {
            host.session_notices = true;
        }
    }

    pub async fn online_count(&self) -> usize {
        self.inner.lock().await.values().filter(|host| !host.tx.is_closed()).count()
    }

    /// Waits for pending device bindings to reach the disk, for a clean shutdown.
    pub fn flush_bindings(&self) {
        self.bindings.flush();
    }

    #[cfg(test)]
    pub(crate) fn device_bindings(&self) -> &DeviceBindings {
        &self.bindings
    }
}
