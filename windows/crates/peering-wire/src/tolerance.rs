//! Reading what a newer peer may have sent: a message whose case, or whose required enum value, this build has no name
//! for is skipped and the session kept, as `MessageCodec.decodeIfKnown` does in RemoteCore. See docs/protocol.md section 1.

use serde::de::{DeserializeOwned, IgnoredAny};
use serde_json::Value;

/// Decodes a message: `Ok(None)` when it names a case, or carries a required enum value, this build has no name for.
/// A payload that is malformed is still an error.
pub fn decode_if_known<T: DeserializeOwned>(payload: &[u8]) -> Result<Option<T>, serde_json::Error> {
    match serde_json::from_slice(payload) {
        Ok(message) => Ok(Some(message)),
        // The parser stops at the name it does not know, so the rest is read here: bytes that are not JSON stay an error.
        Err(error) if names_no_known_case(&error) => serde_json::from_slice::<IgnoredAny>(payload).map(|_| None),
        Err(error) => Err(error),
    }
}

/// As [`decode_if_known`], for a value already parsed: an optional field that holds a choice of its own.
pub fn known_value<T: DeserializeOwned>(value: Value) -> Result<Option<T>, serde_json::Error> {
    match serde_json::from_value(value) {
        Ok(known) => Ok(Some(known)),
        Err(error) if names_no_known_case(&error) => Ok(None),
        Err(error) => Err(error),
    }
}

/// serde reports a case it has no name for through `Error::unknown_variant`, of which serde_json keeps only the text.
fn names_no_known_case(error: &serde_json::Error) -> bool {
    error.is_data() && error.to_string().starts_with("unknown variant `")
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::command::{MouseButton, RemoteCommand};
    use crate::source::CaptureSource;
    use crate::terminal::TerminalRequest;

    fn read(json: &str) -> Result<Option<RemoteCommand>, serde_json::Error> {
        decode_if_known(json.as_bytes())
    }

    #[test]
    fn a_case_this_build_has_no_name_for_is_skipped_whatever_it_carries() {
        for json in [r#"{"teleport":{}}"#, r#"{"teleport":{"to":{"x":1,"y":[2,"three"]}}}"#, r#"{"teleport":7}"#] {
            assert_eq!(read(json).unwrap(), None, "{json}");
        }
        assert_eq!(decode_if_known::<TerminalRequest>(br#"{"teleport":{}}"#).unwrap(), None);
    }

    #[test]
    fn a_message_this_build_knows_is_read() {
        assert_eq!(read(r#"{"mouseDown":{"button":1}}"#).unwrap(), Some(RemoteCommand::MouseDown { button: MouseButton::Right }));
    }

    #[test]
    fn a_required_value_this_build_has_no_name_for_costs_the_message() {
        let unknown_values = [
            r#"{"mouseDown":{"button":7}}"#,
            r#"{"switchSpace":{"direction":"up"}}"#,
            r#"{"performWindowAction":{"windowID":4,"action":"shade"}}"#,
            r#"{"setCaptureSource":{"_0":{"hologram":{"_0":3}}}}"#,
        ];
        for json in unknown_values {
            assert_eq!(read(json).unwrap(), None, "{json}");
        }
        let nested = br#"{"changeFile":{"sessionID":"s","operation":{"create":{"path":"/a","kind":"socket"}}}}"#;
        assert_eq!(decode_if_known::<TerminalRequest>(nested).unwrap(), None);
    }

    #[test]
    fn a_malformed_payload_of_a_known_kind_is_still_an_error() {
        let malformed = [
            "",
            "mouseMove",
            "[]",
            "{}",
            r#"{"mouseDown":{}}"#,
            r#"{"mouseDown":{"button":"left"}}"#,
            r#"{"mouseDown":{"button":300}}"#,
            r#"{"switchSpace":{"direction":4}}"#,
            r#"{"mouseDown":{"button":1}"#,
        ];
        for json in malformed {
            assert!(read(json).is_err(), "{json}");
        }
    }

    #[test]
    fn an_unknown_case_does_not_excuse_bytes_that_are_not_json() {
        assert!(read(r#"{"teleport":{"to":"#).is_err());
        assert!(read(r#"{"teleport":{}} trailing"#).is_err());
    }

    #[test]
    fn a_peers_text_cannot_make_a_malformed_payload_read_as_an_unknown_case() {
        assert!(read(r#"{"mouseDown":{"button":"unknown variant `x`"}}"#).is_err());
        assert!(read(r#"{"pushClipboard":{"text":7,"note":"unknown variant `x`"}}"#).is_err());
    }

    #[test]
    fn a_parsed_value_is_read_by_the_same_rule() {
        let display = serde_json::json!({"display": {"_0": 2}});
        let newer = serde_json::json!({"hologram": {"_0": 2}});
        let broken = serde_json::json!({"display": {"_0": "two"}});

        assert_eq!(known_value::<CaptureSource>(display).unwrap(), Some(CaptureSource::Display { id: 2 }));
        assert_eq!(known_value::<CaptureSource>(newer).unwrap(), None);
        assert!(known_value::<CaptureSource>(broken).is_err());
    }
}
