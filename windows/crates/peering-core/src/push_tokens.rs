//! The push tokens phones register with this Mac, kept across a restart of it. Mirrors `apple/PeeringHost/Terminal/PushTokenStore.swift`.

use std::collections::BTreeMap;
use std::sync::{Mutex, MutexGuard, PoisonError};

use crate::ports::secret_store::{SecretStore, StoreError};

const STORAGE_NAME: &str = "pushTokens";
/// When each phone was last connected, in unix seconds, apart from the tokens so a build from before the stamps still reads them.
const LAST_SEEN_NAME: &str = "pushTokenLastSeen";

/// A phone silent for longer than this is not pushed to: an uninstalled or abandoned app would otherwise be notified for ever.
pub const SILENCE_LIMIT_SECONDS: u64 = 24 * 60 * 60;

/// Whether a phone's token may be used at all: the phone is connected, or was seen within [`SILENCE_LIMIT_SECONDS`]. A phone
/// with no stamp is not reachable.
pub fn may_reach(connected: bool, last_seen: Option<u64>, now: u64) -> bool {
    connected || last_seen.is_some_and(|seen| now.saturating_sub(seen) <= SILENCE_LIMIT_SECONDS)
}

/// Tokens by client id, as lowercase hex of the bytes the phone sent.
///
/// A change is written before it is applied in memory, so a failed write leaves both unchanged. `change_order`
/// is held across the write so two changes are computed from the state the previous one committed; `tokens` is
/// only held for the copy in and out, never across the write.
pub struct PushTokenStore<S: SecretStore> {
    secrets: S,
    tokens: Mutex<BTreeMap<String, String>>,
    last_seen: Mutex<BTreeMap<String, u64>>,
    change_order: Mutex<()>,
}

impl<S: SecretStore> PushTokenStore<S> {
    /// Loads the saved tokens. A value that does not decode as a map of strings is treated as none saved; a read
    /// that fails is an error, because continuing would overwrite the saved tokens on the next change.
    ///
    /// A token with no stamp counts as seen `now`, so tokens saved by a build without stamps start their 24 hours at the
    /// first load. The stamps are saved at once so that day does not restart at every launch.
    pub fn open(secrets: S, now: u64) -> Result<Self, StoreError> {
        let tokens = secrets
            .read(STORAGE_NAME)?
            .and_then(|bytes| serde_json::from_slice::<BTreeMap<String, String>>(&bytes).ok())
            .unwrap_or_default();
        let saved: BTreeMap<String, u64> = secrets
            .read(LAST_SEEN_NAME)
            .ok()
            .flatten()
            .and_then(|bytes| serde_json::from_slice(&bytes).ok())
            .unwrap_or_default();
        let last_seen: BTreeMap<String, u64> = tokens.keys().map(|id| (id.clone(), saved.get(id).copied().unwrap_or(now))).collect();
        let store = Self {
            secrets,
            tokens: Mutex::new(tokens),
            last_seen: Mutex::new(last_seen),
            change_order: Mutex::new(()),
        };
        // A stamp that does not save is given the same `now` at the next load, so the day starts again rather than the phone being dropped.
        let _ = store.save_last_seen(&lock(&store.last_seen));
        Ok(store)
    }

    /// Stores the token for a client, or forgets it when `bytes` is empty. Returns false, changing nothing,
    /// when the change could not be saved.
    #[must_use]
    pub fn register(&self, client_id: &str, bytes: &[u8]) -> bool {
        if bytes.is_empty() {
            return self.forget(client_id);
        }
        self.change(|tokens| {
            tokens.insert(client_id.to_owned(), hex_lowercase(bytes));
        })
    }

    #[must_use]
    pub fn forget(&self, client_id: &str) -> bool {
        self.change(|tokens| {
            tokens.remove(client_id);
        })
    }

    #[must_use]
    pub fn forget_all(&self) -> bool {
        self.change(BTreeMap::clear)
    }

    pub fn token_for(&self, client_id: &str) -> Option<String> {
        lock(&self.tokens).get(client_id).cloned()
    }

    pub fn all(&self) -> BTreeMap<String, String> {
        lock(&self.tokens).clone()
    }

    /// The phone was connected, or has just left. Ignored for a phone with no token, since there is nothing to keep alive.
    /// False when the stamp could not be saved: the older one stays on disk, which only makes the phone age sooner after a
    /// restart, so the caller logs it and carries on.
    #[must_use]
    pub fn seen(&self, client_id: &str, now: u64) -> bool {
        if !lock(&self.tokens).contains_key(client_id) {
            return true;
        }
        let updated = {
            let mut stamps = lock(&self.last_seen);
            stamps.insert(client_id.to_owned(), now);
            stamps.clone()
        };
        self.save_last_seen(&updated)
    }

    /// The token, only if the phone may be pushed to. This is how a push site gets one: the plain [`Self::token_for`] is for
    /// finding a token to forget.
    pub fn pushable_token_for(&self, client_id: &str, connected: bool, now: u64) -> Option<String> {
        let token = lock(&self.tokens).get(client_id).cloned()?;
        let last_seen = lock(&self.last_seen).get(client_id).copied();
        may_reach(connected, last_seen, now).then_some(token)
    }

    /// The tokens of every phone that may be pushed to.
    pub fn pushable_tokens(&self, connected: &dyn Fn(&str) -> bool, now: u64) -> Vec<String> {
        let tokens = lock(&self.tokens).clone();
        let stamps = lock(&self.last_seen).clone();
        tokens
            .into_iter()
            .filter(|(id, _)| may_reach(connected(id), stamps.get(id).copied(), now))
            .map(|(_, token)| token)
            .collect()
    }

    fn save_last_seen(&self, stamps: &BTreeMap<String, u64>) -> bool {
        serde_json::to_vec(stamps).is_ok_and(|encoded| self.secrets.write(LAST_SEEN_NAME, &encoded))
    }

    fn change(&self, edit: impl FnOnce(&mut BTreeMap<String, String>)) -> bool {
        let _order = lock(&self.change_order);
        let mut updated = lock(&self.tokens).clone();
        edit(&mut updated);
        let Ok(encoded) = serde_json::to_vec(&updated) else {
            return false;
        };
        if !self.secrets.write(STORAGE_NAME, &encoded) {
            return false;
        }
        *lock(&self.tokens) = updated;
        let kept: Vec<String> = lock(&self.tokens).keys().cloned().collect();
        lock(&self.last_seen).retain(|id, _| kept.contains(id));
        true
    }
}

fn hex_lowercase(bytes: &[u8]) -> String {
    bytes.iter().map(|byte| format!("{byte:02x}")).collect()
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

#[cfg(test)]
#[path = "push_tokens_tests.rs"]
mod tests;
