//! What the pairing UI observes and answers: the current offer, paired devices and approvals waiting on the Mac user.

use std::collections::BTreeSet;
use std::sync::Arc;

use peering_wire::pairing_payload;

use crate::admission::AddressKey;
use crate::session::actions::HostEvent;
use crate::session::deps::PinStore;

/// The code and QR content a phone scans or compares while pairing is under way.
#[derive(Debug, Clone, PartialEq)]
pub struct PairingOffer {
    /// The session that opened the offer. Only that session may replace or close it.
    pub session: u64,
    pub code: String,
    pub secret_hex: String,
    pub client_name: String,
    pub via_relay: bool,
    pub host_link: String,
    pub code_link: String,
    /// When the offer opened, in the caller's seconds.
    pub opened_at: f64,
    /// Where the session that opened the offer connected from, when the transport knows.
    pub holder: Option<AddressKey>,
    /// The public key the transport proved for the session that opened the offer.
    pub holder_key: Option<Vec<u8>>,
}

#[derive(Debug, Clone, PartialEq)]
pub struct PendingApproval {
    pub id: u64,
    /// The caller's handle for the session waiting on this answer.
    pub session: u64,
    pub client_name: String,
    /// When the prompt was queued, on the monotonic clock the session's own limit is timed on, so a step of the wall clock
    /// cannot show a wrong figure.
    pub requested_at: f64,
}

impl PendingApproval {
    /// Seconds until the session waiting on this answer is ended and the request lapses, counted down on the prompt.
    pub fn seconds_left(&self, now: f64) -> u64 {
        approval_seconds_left(self.requested_at, now)
    }
}

/// Seconds left to answer a prompt queued at `requested_at`. Zero once it has lapsed.
pub fn approval_seconds_left(requested_at: f64, now: f64) -> u64 {
    let elapsed = (now - requested_at).max(0.0);
    (APPROVAL_SECONDS as f64 - elapsed).max(0.0).ceil() as u64
}

/// How long a person has to answer a pairing prompt: the limit the session itself holds to
/// (`AWAITING_APPROVAL_ABSOLUTE_SECONDS`), so the countdown on the prompt ends when the session does.
pub const APPROVAL_SECONDS: u64 = crate::session::liveness::AWAITING_APPROVAL_ABSOLUTE_SECONDS as u64;

/// The answer to route back to the session that asked for it.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ApprovalDecision {
    pub session: u64,
    pub approved: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PairedDeviceEntry {
    pub id: String,
    pub name: String,
    pub last_seen_unix: u64,
}

/// An offer older than this may be replaced by another session's, so a peer that opened one and went quiet cannot keep the
/// pairing screen from everyone else.
pub const OFFER_LIFETIME_SECONDS: f64 = 120.0;

/// Waiting approvals past this are refused outright, so a peer cannot bury the real prompt under its own.
pub const MAXIMUM_PENDING_APPROVALS: usize = 4;

pub struct PairingService {
    host_id: String,
    pins: Arc<dyn PinStore>,
    offer: Option<PairingOffer>,
    /// Sessions whose offer a later attempt of the same phone took over. Their connections are ended by their owners.
    abandoned: BTreeSet<u64>,
    approvals: Vec<PendingApproval>,
    next_approval_id: u64,
}

impl PairingService {
    pub fn new(host_id: &str, pins: Arc<dyn PinStore>) -> Self {
        Self {
            host_id: host_id.to_owned(),
            pins,
            offer: None,
            abandoned: BTreeSet::new(),
            approvals: Vec::new(),
            next_approval_id: 1,
        }
    }

    /// Only the events that change what the user sees are read: a new code opens the offer, a finished
    /// pairing closes it. One pairing is active at a time. A session may replace the offer when it opened it, or when it
    /// connected from the same address as the session that did (a phone that reconnected), or when the offer has outlived
    /// `OFFER_LIFETIME_SECONDS`; any other session's events change nothing. A replacement keeps the time the offer first
    /// opened, so neither a session nor an address can hold the screen past the lifetime against everyone else. A session
    /// whose address is not known (one that came through the relay) counts as nobody's neighbour.
    pub fn apply_event(&mut self, session: u64, address: Option<AddressKey>, event: &HostEvent, now: f64) {
        self.apply_event_from(session, address, None, event, now);
    }

    /// `apply_event` for a session whose public key the transport proved. A phone asking to pair again while its own earlier
    /// attempt still holds the offer (the app was killed mid pairing, or it moved from Wi-Fi to the relay) takes the offer
    /// over at once and the earlier session is marked for its owner to end, instead of the new code going unshown until the
    /// offer lapses. Another key cannot.
    pub fn apply_event_from(&mut self, session: u64, address: Option<AddressKey>, key: Option<&[u8]>, event: &HostEvent, now: f64) {
        match event {
            HostEvent::PairingCode { code, secret, client_name, via_relay } => {
                if let Some(key) = key {
                    self.take_over_from_same_key(session, key);
                }
                if !self.may_replace_offer(session, address, now) {
                    return;
                }
                let first_opened = self.offer.as_ref().filter(|offer| offer.session == session || same_address(offer.holder, address));
                self.offer = Some(PairingOffer {
                    session,
                    code: code.clone(),
                    secret_hex: hex(secret),
                    client_name: client_name.clone(),
                    via_relay: *via_relay,
                    host_link: pairing_payload::host_link(&self.host_id),
                    code_link: pairing_payload::code_link(code, Some(secret.as_slice())),
                    opened_at: first_opened.map_or(now, |offer| offer.opened_at),
                    holder: address,
                    holder_key: key.map(<[u8]>::to_vec),
                });
            }
            HostEvent::PairingCompleted { .. } => self.close_offer_of(session),
            HostEvent::ClientConnected { .. } => {}
        }
    }

    fn take_over_from_same_key(&mut self, session: u64, key: &[u8]) {
        let Some(stale) = self.offer.as_ref().filter(|offer| offer.session != session && offer.holder_key.as_deref() == Some(key)).map(|offer| offer.session) else {
            return;
        };
        self.abandoned.insert(stale);
        self.approvals.retain(|approval| approval.session != stale);
        self.offer = None;
    }

    /// Whether a later attempt of the same phone took this session's offer, so the session should end.
    pub fn is_abandoned(&self, session: u64) -> bool {
        self.abandoned.contains(&session)
    }

    fn may_replace_offer(&self, session: u64, address: Option<AddressKey>, now: f64) -> bool {
        match &self.offer {
            None => true,
            Some(offer) => offer.session == session || same_address(offer.holder, address) || now - offer.opened_at > OFFER_LIFETIME_SECONDS,
        }
    }

    pub fn offer(&self) -> Option<&PairingOffer> {
        self.offer.as_ref()
    }

    /// Queues a prompt for the user. When too many are waiting the answer comes back as a refusal for the caller to deliver.
    pub fn request_approval(&mut self, session: u64, client_name: &str, now: f64) -> Result<u64, ApprovalDecision> {
        if self.approvals.len() >= MAXIMUM_PENDING_APPROVALS {
            return Err(ApprovalDecision { session, approved: false });
        }
        let id = self.next_approval_id;
        self.next_approval_id += 1;
        self.approvals.push(PendingApproval { id, session, client_name: client_name.to_owned(), requested_at: now });
        Ok(id)
    }

    pub fn pending_approvals(&self) -> &[PendingApproval] {
        &self.approvals
    }

    pub fn approve(&mut self, id: u64) -> Option<ApprovalDecision> {
        self.decide(id, true)
    }

    pub fn decline(&mut self, id: u64) -> Option<ApprovalDecision> {
        self.decide(id, false)
    }

    /// Drops the approvals and the offer of a session that ended before the Mac user answered.
    pub fn forget_session(&mut self, session: u64) {
        self.approvals.retain(|approval| approval.session != session);
        self.abandoned.remove(&session);
        self.close_offer_of(session);
    }

    fn close_offer_of(&mut self, session: u64) {
        if self.offer.as_ref().is_some_and(|offer| offer.session == session) {
            self.offer = None;
        }
    }

    pub fn paired_devices(&self) -> Vec<PairedDeviceEntry> {
        self.pins
            .devices()
            .into_iter()
            .map(|device| PairedDeviceEntry { id: device.id, name: device.name, last_seen_unix: device.last_seen_unix })
            .collect()
    }

    /// Returns whether a paired device with this id existed.
    pub fn revoke(&self, client_id: &str) -> bool {
        self.pins.revoke(client_id)
    }

    fn decide(&mut self, id: u64, approved: bool) -> Option<ApprovalDecision> {
        let position = self.approvals.iter().position(|approval| approval.id == id)?;
        let approval = self.approvals.remove(position);
        Some(ApprovalDecision { session: approval.session, approved })
    }
}

fn same_address(held: Option<AddressKey>, other: Option<AddressKey>) -> bool {
    matches!((held, other), (Some(held), Some(other)) if held == other)
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|byte| format!("{byte:02x}")).collect()
}

#[cfg(test)]
#[path = "pairing_tests.rs"]
mod tests;

#[cfg(test)]
#[path = "pairing_takeover_tests.rs"]
mod takeover_tests;
