use super::concealment::SECRET_MARKS;
use super::*;

#[test]
fn text_is_stored_with_a_terminating_zero() {
    assert_eq!(utf16_with_terminator("hi"), [104, 105, 0]);
    assert_eq!(utf16_with_terminator(""), [0]);
}

#[test]
fn text_outside_the_basic_plane_survives_a_round_trip() {
    let text = "naïve 😀 日本";
    assert_eq!(text_from_utf16(&utf16_with_terminator(text)), text);
}

#[test]
fn reading_stops_at_the_first_zero() {
    assert_eq!(text_from_utf16(&[104, 105, 0, 120, 121]), "hi");
}

#[test]
fn reading_without_a_terminator_takes_everything() {
    assert_eq!(text_from_utf16(&[104, 105]), "hi");
}

#[test]
fn a_lone_surrogate_becomes_the_replacement_character() {
    assert_eq!(text_from_utf16(&[0xD800, 0]), "\u{FFFD}");
}

/// Whether a copy carrying one format, holding `data`, counts as a secret.
fn conceals(format_name: &str, data: &[u8]) -> bool {
    SECRET_MARKS.iter().any(|mark| mark.format_name == format_name && mark.conceals(Some(data)))
}

#[test]
fn a_format_that_excludes_a_copy_does_so_whatever_it_holds() {
    for name in ["ExcludeClipboardContentFromMonitorProcessing", "Clipboard Viewer Ignore"] {
        assert!(conceals(name, b"1"));
        assert!(SECRET_MARKS.iter().any(|mark| mark.format_name == name && mark.conceals(None)));
    }
}

#[test]
fn a_history_or_cloud_format_marks_a_secret_only_with_a_zero() {
    for name in ["CanIncludeInClipboardHistory", "CanUploadToCloudClipboard"] {
        assert!(conceals(name, &[0, 0, 0, 0]));
        assert!(conceals(name, &[0, 0, 0, 0, 9, 9, 9, 9]), "only the first four bytes are the value");
        assert!(!conceals(name, &[1, 0, 0, 0]), "one asks for the copy to be kept");
        assert!(!conceals(name, &[0, 0]), "too short to be the value");
    }
}
