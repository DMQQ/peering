//! The collaborators a host session needs from its caller: randomness, the pin store and who else is connected.

use std::collections::BTreeSet;
use std::sync::Arc;

use crate::ports::clock::Clock;

/// Fresh values for one pairing. The ephemeral key is a P-256 point as 65 uncompressed bytes; the core
/// never performs key agreement, so the bytes only feed the transcript.
pub trait Random {
    fn ephemeral_public_key(&mut self) -> Vec<u8>;
    fn nonce(&mut self) -> Vec<u8>;
    fn secret(&mut self) -> Vec<u8>;
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PairedDevice {
    pub id: String,
    pub name: String,
    pub public_key: Vec<u8>,
    pub last_seen_unix: u64,
}

/// The paired clients, keyed by device id. `record` and `revoke` report whether the change was stored.
pub trait PinStore: Send + Sync {
    /// False when a stored list is there but could not be read. Then a missing pin says nothing about the phone: treated as
    /// unpaired, it would be walked through a pairing that cannot be saved, over pins that may be intact.
    fn is_readable(&self) -> bool;
    fn pin_for(&self, client_id: &str) -> Option<Vec<u8>>;
    fn record(&self, device: &PairedDevice) -> bool;
    fn mark_seen(&self, client_id: &str, unix_seconds: u64);
    fn devices(&self) -> Vec<PairedDevice>;
    fn revoke(&self, client_id: &str) -> bool;
}

/// Whether a phone may join while others are connected.
pub trait Admission {
    /// The devices to end once this phone is authorised, or `None` when it is turned away. `takes_over` is set only for a
    /// phone that asked to and proved a pinned key.
    fn admit(&self, client_id: &str, takes_over: bool) -> Option<BTreeSet<String>>;
}

/// Whether `public_key` belongs to a device this host paired with. A public key is not a secret, so a plain comparison is fine.
pub fn is_pinned_key(pins: &dyn PinStore, public_key: &[u8]) -> bool {
    !public_key.is_empty() && pins.devices().iter().any(|device| device.public_key == public_key)
}

pub struct HostDeps {
    pub random: Box<dyn Random>,
    pub pins: Arc<dyn PinStore>,
    pub clock: Arc<dyn Clock>,
    pub admission: Box<dyn Admission>,
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::session::test_support::MemoryPins;

    fn paired(key: u8) -> MemoryPins {
        MemoryPins::with_device(PairedDevice { id: "phone".to_owned(), name: "Pixel".to_owned(), public_key: vec![key; 65], last_seen_unix: 0 })
    }

    #[test]
    fn a_key_a_device_was_paired_with_is_pinned() {
        assert!(is_pinned_key(&paired(7), &[7; 65]));
    }

    #[test]
    fn another_key_is_not_pinned() {
        assert!(!is_pinned_key(&paired(7), &[8; 65]));
    }

    #[test]
    fn an_empty_key_is_never_pinned() {
        assert!(!is_pinned_key(&MemoryPins::default(), &[]));
    }

    #[test]
    fn nothing_is_pinned_before_any_pairing() {
        assert!(!is_pinned_key(&MemoryPins::default(), &[7; 65]));
    }
}
