//! One phone drives a PC at a time. A second device is turned away while the first is present, takes over from one that has
//! gone quiet, and may displace a present one only when it says so and is already paired. Mirrors `SingleDevicePolicy.swift`
//! and `SessionEviction.swift`.

use std::collections::BTreeSet;

/// Phones ping every second, so this much silence is a phone that left without saying so, not one that is idle.
const STALE_AFTER_SECONDS: f64 = 20.0;
/// A phone that said it left the foreground is frozen and sends nothing, so it gets the grace the reaper gives it.
const BACKGROUNDED_STALE_AFTER_SECONDS: f64 = 180.0;
/// Silence a live session of the dialling phone cannot have, including a second route it is still trying.
const OWN_LEFTOVER_AFTER_SECONDS: f64 = 3.0;

/// An authorised session, as far as this decision needs it.
#[derive(Debug, Clone, PartialEq)]
pub struct Peer {
    pub client_id: String,
    pub silence_seconds: f64,
    pub in_background: bool,
}

impl Peer {
    fn is_stale(&self) -> bool {
        self.silence_seconds >= if self.in_background { BACKGROUNDED_STALE_AFTER_SECONDS } else { STALE_AFTER_SECONDS }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Decision {
    /// The devices to end once the newcomer is authorised, and not before: a stranger must not cut off a phone by asking.
    Admit { evicting: BTreeSet<String> },
    Refuse,
}

/// `takes_over` is for a newcomer that asked to displace a present phone and proved who it is by its pinned key.
pub fn decide(newcomer: &str, sessions: &[Peer], takes_over: bool) -> Decision {
    let rivals = || sessions.iter().filter(|peer| peer.client_id != newcomer);
    if !takes_over && rivals().any(|rival| !rival.is_stale()) {
        return Decision::Refuse;
    }
    Decision::Admit { evicting: rivals().map(|rival| rival.client_id.clone()).collect() }
}

/// Whether `peer`'s session ends now that `newcomer` is authorised: a rival decided at the hello, or one the newcomer's own
/// phone left behind. A phone that dials is in the foreground, so its session that says otherwise is dead.
pub fn is_ended_by(newcomer: &str, evicting: &BTreeSet<String>, peer: &Peer) -> bool {
    let is_own_leftover = peer.client_id == newcomer && (peer.in_background || peer.silence_seconds >= OWN_LEFTOVER_AFTER_SECONDS);
    is_own_leftover || evicting.contains(&peer.client_id)
}

#[cfg(test)]
#[path = "single_device_tests.rs"]
mod tests;
