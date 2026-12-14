//! What a received packet does to the connection it was routed to.

use crate::connection::Receipt;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(super) enum Arrival {
    /// A connection opened by this packet that quiche did not take: junk behind a plausible Initial.
    Drop,
    /// Served, but the peer's address and route are not learned from it.
    Serve,
    /// A packet quiche decrypted: the peer is at that address and route.
    NoteAndServe,
}

/// Only a packet quiche decrypted shows the peer at that address and route: junk and forgeries carry readable ids, and learning
/// from one would redirect replies or adopt a relay port. A refused or unread packet on a live connection may still have closed
/// it (an error, a stateless reset), so an existing connection is served whatever the receipt.
pub(super) fn decide(was_existing: bool, receipt: Receipt) -> Arrival {
    match (was_existing, receipt) {
        (_, Receipt::Taken) => Arrival::NoteAndServe,
        (true, _) => Arrival::Serve,
        (false, _) => Arrival::Drop,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_receipt_and_whether_the_connection_existed_decide_what_follows() {
        let table = [
            (true, Receipt::Taken, Arrival::NoteAndServe),
            (true, Receipt::Unread, Arrival::Serve),
            (true, Receipt::Refused, Arrival::Serve),
            (false, Receipt::Taken, Arrival::NoteAndServe),
            (false, Receipt::Unread, Arrival::Drop),
            (false, Receipt::Refused, Arrival::Drop),
        ];
        for (existing, receipt, expected) in table {
            assert_eq!(decide(existing, receipt), expected, "existing {existing}, {receipt:?}");
        }
    }
}
