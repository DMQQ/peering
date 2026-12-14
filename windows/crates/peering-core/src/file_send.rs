//! What becomes of a file someone sends from this PC to the phone: an offer, or the reason it cannot go, and whether there
//! is a phone that can take it. Decided from facts read off the disk and the session, so the rules need neither.
//! Mirrors `apple/PeeringKit/Sources/PeeringKit/FileSend`.

use peering_wire::file_offer::FileOffer;

use crate::files::archive::MAXIMUM_ARCHIVE_BYTES;
use crate::files::path::{parse, virtual_of, VirtualPath};

/// Past what the phone downloads, the same limit as the Files screen's.
pub const MAXIMUM_OFFER_BYTES: u64 = MAXIMUM_ARCHIVE_BYTES;

/// One dropped or chosen item, as read from the disk.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SendItem {
    pub path: String,
    pub is_folder: bool,
    /// None for a folder, and for a file whose size could not be read.
    pub byte_count: Option<u64>,
    pub is_readable: bool,
}

impl SendItem {
    /// The last component of the path, on either kind of separator.
    pub fn name(&self) -> &str {
        self.path.trim_end_matches(['\\', '/']).rsplit(['\\', '/']).next().unwrap_or("")
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Refusal {
    TooLarge { name: String },
    Unreadable { name: String },
}

#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct FileSendPlan {
    pub offers: Vec<FileOffer>,
    pub refusals: Vec<Refusal>,
}

impl FileSendPlan {
    /// A folder's size is known only once it is zipped, so the zip's own limit refuses one that is too large.
    pub fn new(items: &[SendItem], mut make_id: impl FnMut() -> String) -> Self {
        let mut plan = Self::default();
        for item in items {
            let name = item.name().to_owned();
            let native = item.path.replace('/', "\\");
            let wire_path = virtual_of(&native);
            // The Files protocol only takes the wire form, and a drive or share root has no name to show.
            let names_a_place = !name.ends_with(':') && parse(&wire_path) == Ok(VirtualPath::Native(native.trim_end_matches('\\').to_owned()));
            if !item.is_readable || !names_a_place {
                plan.refusals.push(Refusal::Unreadable { name });
            } else if !item.is_folder && item.byte_count.is_some_and(|bytes| bytes > MAXIMUM_OFFER_BYTES) {
                plan.refusals.push(Refusal::TooLarge { name });
            } else {
                let byte_count = if item.is_folder { None } else { item.byte_count.and_then(|bytes| i64::try_from(bytes).ok()) };
                plan.offers.push(FileOffer { id: make_id(), name, path: wire_path, byte_count, is_folder: item.is_folder });
            }
        }
        plan
    }
}

/// The phone using this PC, as the host knows it. One at a time, so there is no choosing.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Phone {
    pub name: String,
    pub accepts_file_offers: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum FileSendAvailability {
    NoPhone,
    /// Connected, but a build from before file offers: it would fail on a message it does not know.
    PhoneNeedsUpdate { phone_name: String },
    Ready { phone_name: String },
}

impl FileSendAvailability {
    pub fn of(phone: Option<&Phone>) -> Self {
        match phone {
            None => Self::NoPhone,
            Some(phone) if phone.accepts_file_offers => Self::Ready { phone_name: phone.name.clone() },
            Some(phone) => Self::PhoneNeedsUpdate { phone_name: phone.name.clone() },
        }
    }
}

/// What happened to one send, for the person to be told. Offers go out only for `Sent`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum FileSendOutcome {
    Sent { names: Vec<String>, phone_name: String, refusals: Vec<Refusal> },
    NoPhone,
    PhoneNeedsUpdate { phone_name: String },
    /// A phone was ready but every item was refused.
    Refused(Vec<Refusal>),
}

impl FileSendOutcome {
    pub fn decide(availability: &FileSendAvailability, plan: &FileSendPlan) -> Self {
        let phone_name = match availability {
            FileSendAvailability::NoPhone => return Self::NoPhone,
            FileSendAvailability::PhoneNeedsUpdate { phone_name } => return Self::PhoneNeedsUpdate { phone_name: phone_name.clone() },
            FileSendAvailability::Ready { phone_name } => phone_name.clone(),
        };
        if plan.offers.is_empty() {
            return Self::Refused(plan.refusals.clone());
        }
        Self::Sent { names: plan.offers.iter().map(|offer| offer.name.clone()).collect(), phone_name, refusals: plan.refusals.clone() }
    }

    pub fn sends_offers(&self) -> bool {
        matches!(self, Self::Sent { .. })
    }
}

#[cfg(test)]
#[path = "file_send_tests.rs"]
mod tests;
