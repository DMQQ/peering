use std::sync::Arc;

use super::*;
use crate::fakes::secret_store::InMemorySecretStore;

const NOW: u64 = 1_000_000;
const DAY: u64 = SILENCE_LIMIT_SECONDS;

/// Lets a test reopen the store over the same saved values, as a restart of the Mac does.
struct SharedSecrets(Arc<InMemorySecretStore>);

impl SecretStore for SharedSecrets {
    fn read(&self, name: &str) -> Result<Option<Vec<u8>>, StoreError> {
        self.0.read(name)
    }
    fn write(&self, name: &str, value: &[u8]) -> bool {
        self.0.write(name, value)
    }
    fn remove(&self, name: &str) -> bool {
        self.0.remove(name)
    }
}

fn empty_store() -> (Arc<InMemorySecretStore>, PushTokenStore<SharedSecrets>) {
    let secrets = Arc::new(InMemorySecretStore::default());
    let store = PushTokenStore::open(SharedSecrets(Arc::clone(&secrets)), NOW).expect("store opens");
    (secrets, store)
}

fn decode_hex(text: &str) -> Vec<u8> {
    (0..text.len())
        .step_by(2)
        .map(|index| u8::from_str_radix(&text[index..index + 2], 16).expect("hex digits"))
        .collect()
}

#[test]
fn registered_bytes_are_kept_as_lowercase_hex() {
    let (_, store) = empty_store();
    assert!(store.register("phone-a", &[0x0a, 0xff, 0x00]));
    assert_eq!(store.token_for("phone-a").as_deref(), Some("0aff00"));
}

#[test]
fn registering_empty_bytes_forgets_the_client() {
    let (_, store) = empty_store();
    assert!(store.register("phone-a", b"token"));
    assert!(store.register("phone-a", &[]));
    assert_eq!(store.token_for("phone-a"), None);
}

#[test]
fn a_later_registration_replaces_the_earlier_token() {
    let (_, store) = empty_store();
    assert!(store.register("phone-a", &[1]));
    assert!(store.register("phone-a", &[2]));
    assert_eq!(store.token_for("phone-a").as_deref(), Some("02"));
}

#[test]
fn an_android_token_sent_as_fcm_prefixed_bytes_round_trips_to_the_same_text() {
    let (_, store) = empty_store();
    let sent = b"fcm:dGVzdC10b2tlbg";
    assert!(store.register("android-phone", sent));
    let stored = store.token_for("android-phone").expect("token is stored");
    assert_eq!(decode_hex(&stored), sent);
}

#[test]
fn forget_all_clears_every_client() {
    let (_, store) = empty_store();
    assert!(store.register("phone-a", &[1]));
    assert!(store.register("phone-b", &[2]));
    assert!(store.forget_all());
    assert!(store.all().is_empty());
}

#[test]
fn tokens_survive_reopening_the_store() {
    let (secrets, store) = empty_store();
    assert!(store.register("phone-a", &[0xab]));
    drop(store);
    let reopened = PushTokenStore::open(SharedSecrets(secrets), NOW).expect("store opens");
    assert_eq!(reopened.token_for("phone-a").as_deref(), Some("ab"));
}

#[test]
fn a_failed_write_leaves_the_memory_unchanged() {
    let (secrets, store) = empty_store();
    assert!(store.register("phone-a", &[1]));
    secrets.set_fail_writes(true);
    assert!(!store.register("phone-a", &[2]));
    assert!(!store.register("phone-b", &[3]));
    assert!(!store.forget("phone-a"));
    assert!(!store.forget_all());
    assert_eq!(store.all().len(), 1);
    assert_eq!(store.token_for("phone-a").as_deref(), Some("01"));
}

#[test]
fn a_failed_write_is_not_visible_after_a_restart() {
    let (secrets, store) = empty_store();
    secrets.set_fail_writes(true);
    assert!(!store.register("phone-a", &[1]));
    drop(store);
    let reopened = PushTokenStore::open(SharedSecrets(secrets), NOW).expect("store opens");
    assert!(reopened.all().is_empty());
}

#[test]
fn a_saved_value_that_is_not_a_token_map_is_read_as_none() {
    let secrets = Arc::new(InMemorySecretStore::default());
    assert!(secrets.write(STORAGE_NAME, b"not json"));
    let store = PushTokenStore::open(SharedSecrets(secrets), NOW).expect("store opens");
    assert!(store.all().is_empty());
}

#[test]
fn a_failed_read_refuses_to_open_so_saved_tokens_are_not_overwritten() {
    let secrets = Arc::new(InMemorySecretStore::default());
    assert!(secrets.write(STORAGE_NAME, br#"{"phone-a":"0a"}"#));
    secrets.set_fail_reads(true);
    assert!(PushTokenStore::open(SharedSecrets(Arc::clone(&secrets)), NOW).is_err());
    secrets.set_fail_reads(false);
    let store = PushTokenStore::open(SharedSecrets(secrets), NOW).expect("store opens");
    assert_eq!(store.token_for("phone-a").as_deref(), Some("0a"));
}

#[test]
fn a_phone_that_is_connected_may_be_pushed_to_however_long_ago_it_was_seen() {
    assert!(may_reach(true, None, NOW));
    assert!(may_reach(true, Some(0), NOW));
}

#[test]
fn a_phone_seen_within_a_day_may_be_pushed_to_and_one_seen_longer_ago_may_not() {
    assert!(may_reach(false, Some(NOW - DAY), NOW), "exactly a day is allowed");
    assert!(!may_reach(false, Some(NOW - DAY - 1), NOW));
}

#[test]
fn a_phone_with_no_stamp_is_not_reachable() {
    assert!(!may_reach(false, None, NOW));
}

#[test]
fn a_token_registered_and_seen_is_pushable_until_a_day_after_the_phone_left() {
    let (_, store) = empty_store();
    assert!(store.register("phone-a", &[1]));
    assert_eq!(store.pushable_token_for("phone-a", false, NOW), None, "registered but never seen");
    assert!(store.seen("phone-a", NOW));
    assert_eq!(store.pushable_token_for("phone-a", false, NOW + DAY).as_deref(), Some("01"));
    assert_eq!(store.pushable_token_for("phone-a", false, NOW + DAY + 1), None);
    assert_eq!(store.pushable_token_for("phone-a", true, NOW + 10 * DAY).as_deref(), Some("01"));
    assert_eq!(store.token_for("phone-a").as_deref(), Some("01"), "the plain lookup still finds it, to be forgotten");
}

#[test]
fn seeing_a_phone_with_no_token_stores_nothing() {
    let (secrets, store) = empty_store();
    assert!(store.seen("stranger", NOW));
    drop(store);
    let reopened = PushTokenStore::open(SharedSecrets(secrets), NOW + 5 * DAY).expect("store opens");
    assert!(reopened.all().is_empty());
    assert_eq!(reopened.pushable_token_for("stranger", false, NOW + 5 * DAY), None);
}

#[test]
fn pushable_tokens_are_those_of_connected_or_recent_phones() {
    let (_, store) = empty_store();
    for (id, byte) in [("recent", 1), ("old", 2), ("here", 3)] {
        assert!(store.register(id, &[byte]));
    }
    assert!(store.seen("recent", NOW));
    assert!(store.seen("old", NOW - 2 * DAY));
    assert!(store.seen("here", NOW - 2 * DAY));
    let mut tokens = store.pushable_tokens(&|id| id == "here", NOW);
    tokens.sort();
    assert_eq!(tokens, ["01", "03"]);
}

#[test]
fn tokens_saved_before_stamps_existed_start_their_day_at_the_first_load() {
    let secrets = Arc::new(InMemorySecretStore::default());
    assert!(secrets.write(STORAGE_NAME, br#"{"phone-a":"0a"}"#));
    let first = PushTokenStore::open(SharedSecrets(Arc::clone(&secrets)), NOW).expect("store opens");
    assert_eq!(first.pushable_token_for("phone-a", false, NOW + DAY).as_deref(), Some("0a"));
    drop(first);
    let second = PushTokenStore::open(SharedSecrets(secrets), NOW + DAY + 100).expect("store opens");
    assert_eq!(second.pushable_token_for("phone-a", false, NOW + DAY + 100), None, "the day did not restart at the second launch");
}

#[test]
fn a_forgotten_phone_loses_its_stamp_and_a_new_registration_starts_unstamped() {
    let (secrets, store) = empty_store();
    assert!(store.register("phone-a", &[1]));
    assert!(store.seen("phone-a", NOW));
    assert!(store.register("phone-a", &[]));
    assert!(store.register("phone-a", &[2]));
    assert_eq!(store.pushable_token_for("phone-a", false, NOW), None);
    drop(store);
    let reopened = PushTokenStore::open(SharedSecrets(secrets), NOW).expect("store opens");
    assert_eq!(reopened.token_for("phone-a").as_deref(), Some("02"));
}

#[test]
fn the_tokens_are_still_stored_as_a_plain_map_a_build_without_stamps_can_read() {
    let (secrets, store) = empty_store();
    assert!(store.register("phone-a", &[0xab]));
    assert!(store.seen("phone-a", NOW));
    let saved = secrets.read(STORAGE_NAME).unwrap().expect("tokens saved");
    let map: BTreeMap<String, String> = serde_json::from_slice(&saved).expect("a map of strings");
    assert_eq!(map.get("phone-a").map(String::as_str), Some("ab"));
}

#[test]
fn a_stamp_that_cannot_be_saved_is_reported_and_still_counts_in_memory() {
    let (secrets, store) = empty_store();
    assert!(store.register("phone-a", &[1]));
    secrets.set_fail_writes(true);
    assert!(!store.seen("phone-a", NOW), "the caller is told so it can log it");
    assert_eq!(store.pushable_token_for("phone-a", false, NOW).as_deref(), Some("01"));
    assert!(store.seen("stranger", NOW), "a phone with no token needs no stamp, so nothing failed");
}
