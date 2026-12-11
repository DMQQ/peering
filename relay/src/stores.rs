//! Every store that outlives the process, gathered so shutdown flushes all of them.

use std::sync::Arc;

use crate::quota::QuotaTracker;
use crate::signalling::HostRegistry;

pub struct Stores {
    quota: Arc<QuotaTracker>,
    hosts: HostRegistry,
}

impl Stores {
    pub fn new(quota: Arc<QuotaTracker>, hosts: HostRegistry) -> Self {
        Self { quota, hosts }
    }

    /// Waits until relay-time charges, invites and device bindings made so far are on disk.
    /// Blocks the calling thread, so call it off the async runtime.
    pub fn flush_all(&self) {
        self.quota.flush();
        self.quota.referrals().flush();
        self.hosts.flush_bindings();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashSet;
    use std::fs;
    use std::path::PathBuf;
    use std::time::Duration;

    use crate::device_bindings::Binding;
    use crate::config::PlanAllowances;
    use crate::referrals::{ReferralTerms, Referrals};

    fn scratch(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("peeringd-stores-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        dir
    }

    #[test]
    fn flush_all_puts_every_store_on_disk_while_the_process_still_holds_them() {
        let dir = scratch("flush");
        let allowances = PlanAllowances { free_seconds: Some(900), relay_seconds: None };
        let (quota, failure) = QuotaTracker::with_usage_log(allowances, HashSet::new(), Some(dir.join("usage.log")));
        assert!(failure.is_none());
        let (referrals, failure) = Referrals::open(ReferralTerms::default(), Some(dir.join("referrals.jsonl")));
        assert!(failure.is_none());
        let quota = Arc::new(quota.with_referrals(Arc::new(referrals)));
        let (hosts, failure) = HostRegistry::with_bindings(Some(dir.join("devices.jsonl")), 10);
        assert!(failure.is_none());

        quota.record("phone", Duration::from_secs(42));
        let code = quota.referrals().standing("owner", 1_000).expect("issues a code").code;
        assert_eq!(hosts.device_bindings().check_and_bind("mac", Some("04aa")), Binding::Bound);

        let stores = Stores::new(Arc::clone(&quota), hosts);
        stores.flush_all();

        let usage = fs::read_to_string(dir.join("usage.log")).expect("usage written");
        assert!(usage.contains("\"c\":\"phone\"") && usage.contains("\"s\":42"), "{usage}");
        let invites = fs::read_to_string(dir.join("referrals.jsonl")).expect("referrals written");
        assert!(invites.contains(&code), "{invites}");
        let bindings = fs::read_to_string(dir.join("devices.jsonl")).expect("bindings written");
        assert_eq!(bindings, "{\"d\":\"mac\",\"k\":\"04aa\"}\n");
        drop(stores);
        let _ = fs::remove_dir_all(&dir);
    }
}
