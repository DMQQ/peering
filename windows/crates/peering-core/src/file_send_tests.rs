use super::*;

fn id() -> String {
    "00000000-0000-4000-8000-000000000001".to_owned()
}

fn plan(items: &[SendItem]) -> FileSendPlan {
    FileSendPlan::new(items, id)
}

fn file(path: &str, bytes: Option<u64>, readable: bool) -> SendItem {
    SendItem { path: path.to_owned(), is_folder: false, byte_count: bytes, is_readable: readable }
}

#[test]
fn a_readable_file_becomes_an_offer_named_after_its_last_component() {
    let result = plan(&[file(r"C:\Users\me\Desktop\report.pdf", Some(2_100_000), true)]);
    assert_eq!(
        result.offers,
        vec![FileOffer { id: id(), name: "report.pdf".into(), path: "/C:/Users/me/Desktop/report.pdf".into(), byte_count: Some(2_100_000), is_folder: false }]
    );
    assert!(result.refusals.is_empty());
}

#[test]
fn a_file_at_the_download_limit_goes_and_one_byte_more_does_not() {
    assert_eq!(plan(&[file("C:/a/at-limit", Some(MAXIMUM_OFFER_BYTES), true)]).offers.len(), 1);
    assert_eq!(plan(&[file("C:/a/over", Some(MAXIMUM_OFFER_BYTES + 1), true)]).refusals, vec![Refusal::TooLarge { name: "over".into() }]);
}

#[test]
fn a_folder_is_offered_with_no_size_whatever_the_disk_said() {
    let folder = SendItem { path: r"C:\Users\me\Photos\".into(), is_folder: true, byte_count: Some(MAXIMUM_OFFER_BYTES * 4), is_readable: true };
    let result = plan(&[folder]);
    assert_eq!(result.offers[0].name, "Photos");
    assert!(result.offers[0].is_folder);
    assert_eq!(result.offers[0].byte_count, None);
}

#[test]
fn an_unreadable_item_is_refused_even_a_small_one() {
    assert_eq!(plan(&[file(r"C:\private\secret", Some(10), false)]).refusals, vec![Refusal::Unreadable { name: "secret".into() }]);
}

#[test]
fn a_file_whose_size_could_not_be_read_is_still_offered() {
    assert_eq!(plan(&[file("C:/a/b", None, true)]).offers.len(), 1);
}

#[test]
fn a_mixed_drop_keeps_the_good_items_in_order_and_lists_every_refusal() {
    let result = plan(&[
        file("C:/a/one.txt", Some(1), true),
        file("C:/a/huge.mov", Some(MAXIMUM_OFFER_BYTES + 1), true),
        file("C:/a/two.txt", Some(2), true),
        file("C:/a/locked", Some(3), false),
    ]);
    let names: Vec<&str> = result.offers.iter().map(|offer| offer.name.as_str()).collect();
    assert_eq!(names, ["one.txt", "two.txt"]);
    assert_eq!(result.refusals, vec![Refusal::TooLarge { name: "huge.mov".into() }, Refusal::Unreadable { name: "locked".into() }]);
}

#[test]
fn each_offer_gets_its_own_id() {
    let mut next = 0;
    let result = FileSendPlan::new(&[file("C:/a", Some(1), true), file("C:/b", Some(1), true)], || {
        next += 1;
        format!("ID{next}")
    });
    assert_eq!(result.offers.iter().map(|offer| offer.id.as_str()).collect::<Vec<_>>(), ["ID1", "ID2"]);
}

#[test]
fn nothing_dropped_is_nothing_to_send() {
    let result = plan(&[]);
    assert!(result.offers.is_empty() && result.refusals.is_empty());
}

fn phone(accepts: bool) -> Phone {
    Phone { name: "Pixel 9".into(), accepts_file_offers: accepts }
}

#[test]
fn availability_follows_whether_a_phone_is_there_and_can_read_offers() {
    assert_eq!(FileSendAvailability::of(None), FileSendAvailability::NoPhone);
    assert_eq!(FileSendAvailability::of(Some(&phone(false))), FileSendAvailability::PhoneNeedsUpdate { phone_name: "Pixel 9".into() });
    assert_eq!(FileSendAvailability::of(Some(&phone(true))), FileSendAvailability::Ready { phone_name: "Pixel 9".into() });
}

#[test]
fn offers_go_out_only_to_a_ready_phone_and_only_when_something_is_left() {
    let good = plan(&[file("C:/a/x.txt", Some(1), true), file("C:/a/y", Some(1), false)]);
    let ready = FileSendAvailability::of(Some(&phone(true)));
    assert_eq!(
        FileSendOutcome::decide(&ready, &good),
        FileSendOutcome::Sent { names: vec!["x.txt".into()], phone_name: "Pixel 9".into(), refusals: vec![Refusal::Unreadable { name: "y".into() }] }
    );
    assert!(FileSendOutcome::decide(&ready, &good).sends_offers());

    let nothing = plan(&[file("C:/a/y", Some(1), false)]);
    assert_eq!(FileSendOutcome::decide(&ready, &nothing), FileSendOutcome::Refused(vec![Refusal::Unreadable { name: "y".into() }]));

    for availability in [FileSendAvailability::NoPhone, FileSendAvailability::of(Some(&phone(false)))] {
        assert!(!FileSendOutcome::decide(&availability, &good).sends_offers(), "{availability:?}");
    }
    assert_eq!(FileSendOutcome::decide(&FileSendAvailability::NoPhone, &good), FileSendOutcome::NoPhone);
}

#[test]
fn an_offer_carries_the_path_in_the_wire_form_that_reads_back_as_the_native_one() {
    let result = plan(&[file(r"C:\Users\me\x.txt", Some(1), true), file("C:/a/y.txt", Some(1), true)]);
    assert_eq!(result.offers[0].path, "/C:/Users/me/x.txt");
    assert_eq!(parse(&result.offers[0].path), Ok(VirtualPath::Native(r"C:\Users\me\x.txt".to_owned())));
    assert_eq!(parse(&result.offers[1].path), Ok(VirtualPath::Native(r"C:\a\y.txt".to_owned())));
}

#[test]
fn a_drive_root_a_share_and_a_path_the_files_protocol_refuses_are_not_offered() {
    for path in [r"C:\", "C:", r"\\server\share\x.txt", r"C:\a\CON", r"relative\x.txt"] {
        let result = plan(&[file(path, Some(1), true)]);
        assert!(result.offers.is_empty(), "{path}");
        assert_eq!(result.refusals.len(), 1, "{path}");
    }
}
