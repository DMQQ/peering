//! Where the manager gets a phone's push token, and what it hands the host to send.

use crate::ports::secret_store::SecretStore;
use crate::push_tokens::PushTokenStore;

pub trait PushTokens {
    /// Stores the token for a client, or forgets it when `bytes` is empty. False when the change was not saved.
    fn register(&self, client_id: &str, bytes: &[u8]) -> bool;
    /// The phone's token whether or not it may still be pushed to, for finding what to forget.
    fn token_for(&self, client_id: &str) -> Option<String>;
    /// The phone was connected, or has just left. False when the stamp could not be saved.
    fn seen(&self, client_id: &str, now: u64) -> bool;
    /// The phone's token, only if it is connected or was seen in the last day.
    fn pushable_token_for(&self, client_id: &str, connected: bool, now: u64) -> Option<String>;
    /// The tokens of every phone that is connected or was seen in the last day, for a notification that is for whichever phone is paired.
    fn pushable_tokens(&self, connected: &dyn Fn(&str) -> bool, now: u64) -> Vec<String>;
}

impl<S: SecretStore> PushTokens for PushTokenStore<S> {
    fn register(&self, client_id: &str, bytes: &[u8]) -> bool {
        PushTokenStore::register(self, client_id, bytes)
    }

    fn token_for(&self, client_id: &str) -> Option<String> {
        PushTokenStore::token_for(self, client_id)
    }

    fn seen(&self, client_id: &str, now: u64) -> bool {
        PushTokenStore::seen(self, client_id, now)
    }

    fn pushable_token_for(&self, client_id: &str, connected: bool, now: u64) -> Option<String> {
        PushTokenStore::pushable_token_for(self, client_id, connected, now)
    }

    fn pushable_tokens(&self, connected: &dyn Fn(&str) -> bool, now: u64) -> Vec<String> {
        PushTokenStore::pushable_tokens(self, connected, now)
    }
}

impl<T: PushTokens + ?Sized> PushTokens for std::sync::Arc<T> {
    fn register(&self, client_id: &str, bytes: &[u8]) -> bool {
        (**self).register(client_id, bytes)
    }

    fn token_for(&self, client_id: &str) -> Option<String> {
        (**self).token_for(client_id)
    }

    fn seen(&self, client_id: &str, now: u64) -> bool {
        (**self).seen(client_id, now)
    }

    fn pushable_token_for(&self, client_id: &str, connected: bool, now: u64) -> Option<String> {
        (**self).pushable_token_for(client_id, connected, now)
    }

    fn pushable_tokens(&self, connected: &dyn Fn(&str) -> bool, now: u64) -> Vec<String> {
        (**self).pushable_tokens(connected, now)
    }
}

/// A notification for a phone that has no connection to be told on.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PushAlert {
    pub token: String,
    pub title: String,
    pub message: String,
}

/// Which of the known coding agents are installed on this machine.
pub trait AgentLocator {
    fn installed(&self, names: &[&str]) -> Vec<String>;
}
