//! Which push service a device token belongs to.
//!
//! The Mac hex-encodes whatever bytes a phone registered and never looks inside them, so the
//! kind has to travel in the bytes: an Android client registers the ASCII text `fcm:` followed by
//! its Firebase registration token. Everything else is an APNs token, as before.

use std::collections::HashMap;
use std::sync::{Mutex, PoisonError};
use std::time::{Duration, Instant};

use crate::protocol::hex_bytes;

const FCM_PREFIX: &[u8] = b"fcm:";

/// Registration tokens are well under 512 bytes; the cap keeps a hostile value from being decoded at length.
const MAX_TOKEN_BYTES: usize = 512;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PushTarget {
    Apns(String),
    /// The Firebase registration token, without the prefix.
    Fcm(String),
}

pub fn target_for(device_token_hex: &str) -> PushTarget {
    let Some(bytes) = hex_bytes(device_token_hex, MAX_TOKEN_BYTES) else {
        return PushTarget::Apns(device_token_hex.to_owned());
    };
    match bytes.strip_prefix(FCM_PREFIX).map(std::str::from_utf8) {
        Some(Ok(token)) if !token.is_empty() && token.chars().all(is_token_char) => PushTarget::Fcm(token.to_owned()),
        _ => PushTarget::Apns(device_token_hex.to_owned()),
    }
}

/// FCM tokens are URL-safe text with a colon between two parts.
fn is_token_char(c: char) -> bool {
    c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | ':')
}

/// One socket's budget for `notifyDevice`: a burst of twenty, then one a second.
///
/// A registered Mac can name any device token, so without this a single connection spends the
/// relay's APNs and FCM credentials as fast as it can write.
pub struct PushLimiter {
    tokens: f64,
    last: Option<Instant>,
}

const PUSH_BURST: f64 = 20.0;
const PUSH_REFILL_PER_SECOND: f64 = 1.0;

impl Default for PushLimiter {
    fn default() -> Self {
        Self { tokens: PUSH_BURST, last: None }
    }
}

impl PushLimiter {
    pub fn allow(&mut self, now: Instant) -> bool {
        if let Some(last) = self.last {
            let elapsed = now.saturating_duration_since(last).as_secs_f64();
            self.tokens = (self.tokens + elapsed * PUSH_REFILL_PER_SECOND).min(PUSH_BURST);
        }
        self.last = Some(now);
        if self.tokens >= 1.0 {
            self.tokens -= 1.0;
            true
        } else {
            false
        }
    }
}

/// `notifyDevice` pushes per device token across every connection, so a host cannot reset its
/// budget by reconnecting or spread one phone's notices over many sockets.
pub struct SharedPushBudget {
    buckets: Mutex<HashMap<String, (f64, Instant)>>,
    capacity: usize,
}

const DEVICE_BURST: f64 = 30.0;
const DEVICE_REFILL_PER_SECOND: f64 = 0.1;
const MAX_TRACKED_DEVICE_TOKENS: usize = 16384;

impl Default for SharedPushBudget {
    fn default() -> Self {
        Self::with_capacity(MAX_TRACKED_DEVICE_TOKENS)
    }
}

impl SharedPushBudget {
    fn with_capacity(capacity: usize) -> Self {
        Self { buckets: Mutex::new(HashMap::new()), capacity }
    }

    pub fn allow(&self, token: &str, now: Instant) -> bool {
        let mut buckets = self.buckets.lock().unwrap_or_else(PoisonError::into_inner);
        if !buckets.contains_key(token) && buckets.len() >= self.capacity {
            // A bucket that has refilled is indistinguishable from a fresh one, so it can go.
            let refilled = Duration::from_secs_f64(DEVICE_BURST / DEVICE_REFILL_PER_SECOND);
            buckets.retain(|_, (_, last)| now.saturating_duration_since(*last) < refilled);
            if buckets.len() >= self.capacity {
                return false;
            }
        }
        let (tokens, last) = buckets.entry(token.to_owned()).or_insert((DEVICE_BURST, now));
        let elapsed = now.saturating_duration_since(*last).as_secs_f64();
        *tokens = (*tokens + elapsed * DEVICE_REFILL_PER_SECOND).min(DEVICE_BURST);
        *last = now;
        if *tokens >= 1.0 {
            *tokens -= 1.0;
            true
        } else {
            false
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_device_budget_allows_a_burst_of_thirty_then_one_every_ten_seconds() {
        let start = Instant::now();
        let budget = SharedPushBudget::default();
        assert_eq!((0..50).filter(|_| budget.allow("a", start)).count(), 30);
        assert!(!budget.allow("a", start + Duration::from_secs(9)));
        assert!(budget.allow("a", start + Duration::from_secs(10)));
        assert!(!budget.allow("a", start + Duration::from_secs(11)));
    }

    #[test]
    fn the_device_budget_is_per_token() {
        let start = Instant::now();
        let budget = SharedPushBudget::default();
        assert_eq!((0..30).filter(|_| budget.allow("a", start)).count(), 30);
        assert!(budget.allow("b", start));
    }

    #[test]
    fn a_full_device_table_admits_a_new_token_only_once_an_old_one_has_refilled() {
        let start = Instant::now();
        let budget = SharedPushBudget::with_capacity(1);
        assert!(budget.allow("a", start));
        assert!(!budget.allow("b", start + Duration::from_secs(10)));
        assert!(budget.allow("b", start + Duration::from_secs(300)));
    }

    #[test]
    fn the_push_limiter_allows_a_burst_of_twenty_then_one_a_second() {
        let start = Instant::now();
        let mut limiter = PushLimiter::default();
        assert_eq!((0..30).filter(|_| limiter.allow(start)).count(), 20);
        assert!(!limiter.allow(start + Duration::from_millis(900)));
        assert!(limiter.allow(start + Duration::from_millis(1000)));
        assert!(!limiter.allow(start + Duration::from_millis(1100)));
    }

    #[test]
    fn the_push_limiter_never_banks_more_than_the_burst() {
        let start = Instant::now();
        let mut limiter = PushLimiter::default();
        assert!(limiter.allow(start));
        let later = start + Duration::from_secs(3600);
        assert_eq!((0..30).filter(|_| limiter.allow(later)).count(), 20);
    }

    fn hex_of(text: &[u8]) -> String {
        text.iter().map(|b| format!("{b:02x}")).collect()
    }

    #[test]
    fn a_32_byte_token_is_apns() {
        let token = "ab".repeat(32);
        assert_eq!(target_for(&token), PushTarget::Apns(token));
    }

    #[test]
    fn the_prefix_marks_fcm_and_is_removed() {
        let token = hex_of(b"fcm:abc123:APA91b-_x");
        assert_eq!(target_for(&token), PushTarget::Fcm("abc123:APA91b-_x".into()));
    }

    #[test]
    fn a_prefix_with_nothing_after_it_is_not_fcm() {
        let token = hex_of(b"fcm:");
        assert_eq!(target_for(&token), PushTarget::Apns(token));
    }

    #[test]
    fn garbage_and_odd_length_hex_stay_apns() {
        assert_eq!(target_for("not hex"), PushTarget::Apns("not hex".into()));
        assert_eq!(target_for("abc"), PushTarget::Apns("abc".into()));
    }

    #[test]
    fn text_outside_the_token_alphabet_is_not_fcm() {
        let token = hex_of(b"fcm:bad token");
        assert_eq!(target_for(&token), PushTarget::Apns(token));
    }

    #[test]
    fn an_oversized_value_is_not_decoded() {
        let token = "61".repeat(600);
        assert_eq!(target_for(&token), PushTarget::Apns(token));
    }
}
