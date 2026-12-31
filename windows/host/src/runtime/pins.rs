//! The paired devices, kept in the secret store as one JSON list. A failed write leaves the previous list in memory
//! and on disk, so a pairing that could not be saved is reported as not saved. A list that is there but does not decode
//! is never read as empty: the bytes are copied aside, the stored list is left untouched, and every change is refused
//! until the person deals with it.

use std::sync::{Arc, Mutex, MutexGuard};

use peering_core::paired_list::{reset_unreadable, ResetOutcome};
use peering_core::ports::secret_store::{SecretStore, StoreError};
use peering_core::session::deps::{PairedDevice, PinStore};
use serde::{Deserialize, Serialize};

use super::lock::lock_ignoring_poison;

const STORAGE_NAME: &str = "pairedDevices";
/// Secret names cannot hold a dot, so the kept copy is `pairedDevices-bad` rather than `pairedDevices.bad`.
const KEPT_COPY_NAME: &str = "pairedDevices-bad";

#[derive(Serialize, Deserialize)]
struct StoredDevice {
    id: String,
    name: String,
    public_key: String,
    last_seen_unix: u64,
}

pub struct SecretPins {
    secrets: Arc<dyn SecretStore + Send + Sync>,
    devices: Mutex<Vec<PairedDevice>>,
    unreadable: Mutex<Option<Unreadable>>,
}

/// What happened to a stored list that did not decode.
#[derive(Clone, Copy)]
struct Unreadable {
    copy_kept: bool,
}

impl SecretPins {
    /// A read that fails is an error: an empty list here would let the next pairing overwrite every saved device.
    pub fn open(secrets: Arc<dyn SecretStore + Send + Sync>) -> Result<Self, StoreError> {
        let (devices, unreadable) = match secrets.read(STORAGE_NAME)? {
            None => (Vec::new(), None),
            Some(bytes) => match decode(&bytes) {
                Some(devices) => (devices, None),
                None => (Vec::new(), Some(Unreadable { copy_kept: secrets.write(KEPT_COPY_NAME, &bytes) })),
            },
        };
        Ok(Self { secrets, devices: Mutex::new(devices), unreadable: Mutex::new(unreadable) })
    }

    /// The sentence for the window when the stored list could not be read, else `None`.
    pub fn load_problem(&self) -> Option<String> {
        self.unreadable().map(|unreadable| crate::strings::paired_list_unreadable(unreadable.copy_kept))
    }

    fn unreadable(&self) -> Option<Unreadable> {
        *lock_ignoring_poison(&self.unreadable)
    }

    /// Moves the list that could not be read to the kept copy and starts a fresh empty one. Changes are accepted again
    /// only when that worked. A list that reads fine now is not touched and stays refused: the devices in memory are the
    /// empty ones from the failed read, and accepting a change would save over the readable list.
    pub fn reset_unreadable(&self) -> ResetOutcome {
        let mut unreadable = lock_ignoring_poison(&self.unreadable);
        let outcome = reset_unreadable(self.secrets.as_ref(), STORAGE_NAME, KEPT_COPY_NAME, |bytes| decode(bytes).is_some());
        if matches!(outcome, ResetOutcome::Done | ResetOutcome::NothingStored) {
            *unreadable = None;
        }
        outcome
    }

    fn locked(&self) -> MutexGuard<'_, Vec<PairedDevice>> {
        lock_ignoring_poison(&self.devices)
    }

    fn save(&self, devices: &[PairedDevice]) -> bool {
        let stored: Vec<StoredDevice> = devices.iter().map(stored_from).collect();
        match serde_json::to_vec(&stored) {
            Ok(bytes) => self.secrets.write(STORAGE_NAME, &bytes),
            Err(_) => false,
        }
    }
}

/// `None` when the bytes are not a list of devices. One entry that does not decode makes the whole list unreadable:
/// dropping it quietly would let the next save erase it.
fn decode(bytes: &[u8]) -> Option<Vec<PairedDevice>> {
    let stored: Vec<StoredDevice> = serde_json::from_slice(bytes).ok()?;
    stored
        .into_iter()
        .map(|device| {
            Some(PairedDevice {
                id: device.id,
                name: device.name,
                public_key: hex::decode(device.public_key).ok()?,
                last_seen_unix: device.last_seen_unix,
            })
        })
        .collect()
}

fn stored_from(device: &PairedDevice) -> StoredDevice {
    StoredDevice {
        id: device.id.clone(),
        name: device.name.clone(),
        public_key: hex::encode(&device.public_key),
        last_seen_unix: device.last_seen_unix,
    }
}

impl PinStore for SecretPins {
    fn is_readable(&self) -> bool {
        self.unreadable().is_none()
    }

    fn pin_for(&self, client_id: &str) -> Option<Vec<u8>> {
        self.locked().iter().find(|device| device.id == client_id).map(|device| device.public_key.clone())
    }

    fn record(&self, device: &PairedDevice) -> bool {
        if self.unreadable().is_some() {
            return false;
        }
        let mut devices = self.locked();
        let mut next = devices.clone();
        match next.iter_mut().find(|known| known.id == device.id) {
            Some(known) => *known = device.clone(),
            None => next.push(device.clone()),
        }
        if !self.save(&next) {
            return false;
        }
        *devices = next;
        true
    }

    fn mark_seen(&self, client_id: &str, unix_seconds: u64) {
        if self.unreadable().is_some() {
            return;
        }
        let mut devices = self.locked();
        let mut next = devices.clone();
        if let Some(known) = next.iter_mut().find(|known| known.id == client_id) {
            known.last_seen_unix = unix_seconds;
        }
        // last_seen is informational: a failed write keeps the new time in memory until the next successful save.
        let _saved = self.save(&next);
        *devices = next;
    }

    fn devices(&self) -> Vec<PairedDevice> {
        self.locked().clone()
    }

    fn revoke(&self, client_id: &str) -> bool {
        if self.unreadable().is_some() {
            return false;
        }
        let mut devices = self.locked();
        let next: Vec<PairedDevice> = devices.iter().filter(|known| known.id != client_id).cloned().collect();
        if next.len() == devices.len() {
            return true;
        }
        if !self.save(&next) {
            return false;
        }
        *devices = next;
        true
    }
}

#[cfg(test)]
#[path = "pins_tests.rs"]
mod tests;
