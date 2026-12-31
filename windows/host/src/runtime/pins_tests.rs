use peering_core::fakes::secret_store::InMemorySecretStore;

use super::*;

fn device(id: &str) -> PairedDevice {
    PairedDevice { id: id.to_owned(), name: "Pixel".to_owned(), public_key: vec![1, 2, 3], last_seen_unix: 5 }
}

fn open(store: &Arc<InMemorySecretStore>) -> SecretPins {
    SecretPins::open(store.clone()).expect("the store reads")
}

fn put(store: &InMemorySecretStore, bytes: &[u8]) {
    assert!(store.write(STORAGE_NAME, bytes));
}

#[test]
fn a_saved_list_reads_back() {
    let store = Arc::new(InMemorySecretStore::default());
    assert!(open(&store).record(&device("a")));
    let reopened = open(&store);
    assert_eq!(reopened.devices().len(), 1);
    assert!(reopened.load_problem().is_none());
}

#[test]
fn a_list_that_is_not_json_is_kept_as_a_copy_and_not_read_as_empty() {
    let store = Arc::new(InMemorySecretStore::default());
    put(&store, b"{ not a list");
    let pins = open(&store);
    assert!(pins.devices().is_empty());
    assert!(pins.load_problem().is_some());
    assert_eq!(store.read(KEPT_COPY_NAME).expect("reads"), Some(b"{ not a list".to_vec()));
}

#[test]
fn an_unreadable_list_is_not_overwritten_by_the_next_pairing() {
    let store = Arc::new(InMemorySecretStore::default());
    put(&store, b"garbage");
    let pins = open(&store);
    assert!(!pins.record(&device("new")));
    assert_eq!(store.read(STORAGE_NAME).expect("reads"), Some(b"garbage".to_vec()));
}

#[test]
fn an_unreadable_list_refuses_forgetting_and_leaves_the_bytes_alone() {
    let store = Arc::new(InMemorySecretStore::default());
    put(&store, b"garbage");
    let pins = open(&store);
    assert!(!pins.revoke("anyone"));
    pins.mark_seen("anyone", 9);
    assert_eq!(store.read(STORAGE_NAME).expect("reads"), Some(b"garbage".to_vec()));
}

#[test]
fn one_entry_with_a_broken_key_makes_the_whole_list_unreadable() {
    let store = Arc::new(InMemorySecretStore::default());
    let list = br#"[{"id":"a","name":"A","public_key":"010203","last_seen_unix":1},{"id":"b","name":"B","public_key":"zz","last_seen_unix":1}]"#;
    put(&store, list);
    let pins = open(&store);
    assert!(pins.load_problem().is_some());
    assert!(pins.pin_for("a").is_none());
    assert_eq!(store.read(STORAGE_NAME).expect("reads"), Some(list.to_vec()));
}

#[test]
fn the_problem_says_whether_a_copy_was_kept() {
    let store = Arc::new(InMemorySecretStore::default());
    put(&store, b"garbage");
    store.set_fail_writes(true);
    let without_copy = open(&store).load_problem().expect("a problem");
    store.set_fail_writes(false);
    let with_copy = open(&store).load_problem().expect("a problem");
    assert_ne!(without_copy, with_copy);
}

#[test]
fn a_store_that_cannot_be_read_fails_the_open() {
    let store = Arc::new(InMemorySecretStore::default());
    store.set_fail_reads(true);
    assert!(SecretPins::open(store.clone()).is_err());
}

#[test]
fn resetting_an_unreadable_list_keeps_the_bytes_aside_and_accepts_pairings_again() {
    let store = Arc::new(InMemorySecretStore::default());
    put(&store, b"garbage");
    let pins = open(&store);
    assert!(pins.load_problem().is_some());

    assert_eq!(pins.reset_unreadable(), ResetOutcome::Done);

    assert!(pins.load_problem().is_none());
    assert_eq!(store.read(KEPT_COPY_NAME).expect("reads"), Some(b"garbage".to_vec()));
    assert!(pins.record(&device("new")));
    assert_eq!(open(&store).devices().len(), 1);
}

#[test]
fn a_reset_that_could_not_keep_a_copy_leaves_the_list_refusing_changes() {
    let store = Arc::new(InMemorySecretStore::default());
    put(&store, b"garbage");
    let pins = open(&store);
    store.set_fail_writes(true);

    assert_eq!(pins.reset_unreadable(), ResetOutcome::BackupFailed);

    store.set_fail_writes(false);
    assert!(!pins.record(&device("new")));
    assert_eq!(store.read(STORAGE_NAME).expect("reads"), Some(b"garbage".to_vec()));
}

#[test]
fn a_reset_asked_of_a_readable_list_changes_nothing() {
    let store = Arc::new(InMemorySecretStore::default());
    let pins = open(&store);
    assert!(pins.record(&device("a")));
    assert_eq!(pins.reset_unreadable(), ResetOutcome::NotNeeded);
    assert_eq!(pins.devices().len(), 1);
}

#[test]
fn a_list_that_became_readable_after_the_failed_read_stays_refused_until_a_restart() {
    let store = Arc::new(InMemorySecretStore::default());
    put(&store, b"garbage");
    let pins = open(&store);
    put(&store, b"[]");
    assert_eq!(pins.reset_unreadable(), ResetOutcome::NotNeeded);
    assert!(pins.load_problem().is_some());
    assert!(!pins.record(&device("new")));
}

#[test]
fn a_list_that_decodes_but_is_empty_is_a_normal_empty_list() {
    let store = Arc::new(InMemorySecretStore::default());
    put(&store, b"[]");
    let pins = open(&store);
    assert!(pins.load_problem().is_none());
    assert!(pins.record(&device("a")));
}
