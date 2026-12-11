use std::net::{Ipv4Addr, SocketAddr};
use std::sync::Arc;

use super::Token;
use crate::config::PlanAllowances;
use crate::quota::{Account, Plan, QuotaTracker};

pub(crate) const CLIENT: Token = [1u8; 16];
pub(crate) const HOST: Token = [2u8; 16];

/// A free client's account, with the tracker behind it handed back as well.
///
/// The tests in this module are about the registry rather than about money, so what the account
/// says is never read: what matters is that a session has one to carry and to hand to a splice.
/// The tracker comes back beside it so that a test which wants to know what was charged can
/// look, and so that the `Arc` in the account is plainly not the only handle to it.
pub(crate) fn client_account() -> (Arc<QuotaTracker>, Account) {
    let tracker = Arc::new(QuotaTracker::new(PlanAllowances::default(), Default::default()));
    let account = tracker.account("phone", None, Plan::Free);
    (tracker, account)
}

pub(crate) fn addr(last: u8, port: u16) -> SocketAddr {
    SocketAddr::from((Ipv4Addr::new(127, 0, 0, last), port))
}

/// A token for session `n`, so a test with many sessions can name them without listing them.
pub(crate) fn token(n: u8) -> Token {
    [n; 16]
}
