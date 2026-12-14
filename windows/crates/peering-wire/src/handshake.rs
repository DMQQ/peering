//! Control messages of the handshake and pairing exchange (protocol.md sections 5, 6 and 9).
//! Field names are the exact Swift JSON keys; `clientID` and `serverID` keep their capital ID.

use crate::framing::{Frame, MessageKind};
use crate::swift_enum::{base64_bytes, base64_bytes_option};
use serde::{Deserialize, Serialize};
use serde_json::Value;

pub use crate::video_transport::{VideoKeyGrant, VideoTransportKind, VideoTransportRequest};

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ClientHello {
    #[serde(rename = "clientID")]
    pub client_id: String,
    pub client_name: String,
    pub protocol_version: u16,
    /// Advisory: the host decides, since only it knows its pin store.
    pub wants_pairing: bool,
    /// A `CaptureSource`, kept as raw JSON until the source model exists.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub resume_source: Option<Value>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub lost_pairing: Option<bool>,
    /// Such as `android`. Absent from a client that predates the field.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub client_platform: Option<String>,
    /// Codec names the client decodes, such as `h264`. Absent means the client takes only H.264.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub video_codecs: Option<Vec<String>>,
    /// The phone chose to displace the phone using this host. Honoured only for a pinned key.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub takes_over: Option<bool>,
    /// The client probes addresses the host announces on the datagram lane. Absent reads as no.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub supports_direct_candidates: Option<bool>,
    /// The client sends the frame protocol over independent streams. Absent reads as no.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub supports_streams: Option<bool>,
    /// A random tag of one connection attempt, so the phone's and the host's records can be joined.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub session_ref: Option<String>,
    /// The client reads the frontmost app kind. Absent reads as no.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub supports_frontmost_app: Option<bool>,
    /// The client decodes agent thinking events. Absent reads as no.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reads_agent_thinking: Option<bool>,
    /// The client reads the wallpaper kind. Absent reads as no.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reads_wallpaper: Option<bool>,
    /// The client reads the file offer kind. Absent reads as no.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub accepts_file_offers: Option<bool>,
}

impl ClientHello {
    /// The host skips pairing for a pinned key, unless the phone says it lost the pin for this Mac.
    pub fn host_treats_as_paired(client_key_is_pinned: bool, lost_pairing: Option<bool>) -> bool {
        client_key_is_pinned && lost_pairing != Some(true)
    }
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ServerHello {
    #[serde(rename = "serverID")]
    pub server_id: String,
    pub host_name: String,
    pub protocol_version: u16,
    pub already_paired: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub mac_addresses: Option<Vec<String>>,
    /// Whether this host pushes terminal alerts to a phone that is still connected.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub pushes_terminal_alerts_while_connected: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub agent_chat_agents: Option<Vec<String>>,
    /// `windows` from this host. Absent from a host that predates the field.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub host_platform: Option<String>,
    /// Absent reads as no: the host has no virtual display to manage.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub supports_virtual_display_management: Option<bool>,
    /// The host reads pointer movement from a direct datagram. Absent reads as no.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub supports_direct_input: Option<bool>,
    /// The host answers a client that asked for streams with streams. Absent reads as no.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub supports_streams: Option<bool>,
    /// The host answers a path ping on a QUIC session. Absent reads as no.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub answers_path_pings: Option<bool>,
    /// The host reads the phone's own direct candidates on a QUIC session. Absent reads as no.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub accepts_client_candidates: Option<bool>,
    /// The host app's version, so a report from the field names the build on the other end.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub host_app_version: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub host_app_build: Option<String>,
    /// The host's operating system version, such as `10.0.22631`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub host_system_version: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PairingCommit {
    #[serde(with = "base64_bytes")]
    pub commitment: Vec<u8>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PairingReveal {
    #[serde(with = "base64_bytes")]
    pub ephemeral_public_key: Vec<u8>,
    #[serde(with = "base64_bytes")]
    pub nonce: Vec<u8>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PairConfirm {
    pub accepted: bool,
    /// Absent when the digits were typed rather than scanned.
    #[serde(default, skip_serializing_if = "Option::is_none", with = "base64_bytes_option")]
    pub proof: Option<Vec<u8>>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PairResult {
    pub accepted: bool,
    /// Present when `accepted` is false.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
}

/// A standing condition on the host. A nil `message` clears it.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct NoticePayload {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub message: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub symbol: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub locked_display_id: Option<u32>,
    /// A stable name for the condition (`captureNoFrames`, `captureRecovering`), for a client that wants to treat it
    /// specially. A client that does not know it shows the message.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub code: Option<String>,
}

/// A pong is matched to its ping by this number.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PingPayload {
    pub sequence: u64,
}

/// Whether the phone is out of the foreground.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ClientStatePayload {
    pub background: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ErrorPayload {
    pub code: String,
    pub message: String,
}

impl ErrorPayload {
    /// The user pressed Stop on the host. The client must not reconnect.
    pub const HOST_STOPPED_CODE: &'static str = "hostStopped";

    /// The frame that tells a client hosting stopped, so it ends instead of reconnecting in a loop.
    pub fn host_stopped_frame() -> Frame {
        let payload = Self { code: Self::HOST_STOPPED_CODE.to_owned(), message: "Hosting stopped on this PC.".to_owned() };
        // Derived Serialize over strings.
        Frame::new(MessageKind::Error, serde_json::to_vec(&payload).expect("an error payload always serialises"))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::vectors_dir::load;
    use serde::de::DeserializeOwned;

    fn round_trip<T: Serialize + DeserializeOwned>(json: &str) {
        let original: Value = serde_json::from_str(json).expect("vector is JSON");
        let parsed: T = serde_json::from_str(json).expect("vector decodes into the model");
        assert_eq!(serde_json::to_value(&parsed).expect("model encodes"), original);
    }

    #[test]
    fn the_host_stopped_frame_is_an_error_with_the_code_clients_must_not_retry_on() {
        let frame = ErrorPayload::host_stopped_frame();
        assert_eq!(frame.kind, MessageKind::Error);
        let payload: ErrorPayload = serde_json::from_slice(&frame.payload).expect("the payload decodes");
        assert_eq!(payload.code, "hostStopped");
    }

    #[test]
    fn every_handshake_vector_round_trips_through_its_model() {
        type VectorCheck = fn(&str);
        let table: [(&str, VectorCheck); 10] = [
            ("clientHello", round_trip::<ClientHello>),
            ("serverHello", round_trip::<ServerHello>),
            ("pairCommit", round_trip::<PairingCommit>),
            ("pairReveal", round_trip::<PairingReveal>),
            ("pairConfirm", round_trip::<PairConfirm>),
            ("pairResult", round_trip::<PairResult>),
            ("ping", round_trip::<PingPayload>),
            ("error", round_trip::<ErrorPayload>),
            ("videoKey", round_trip::<VideoKeyGrant>),
            ("videoTransport", round_trip::<VideoTransportRequest>),
        ];
        let cases = load("messages.json")["cases"].as_array().expect("cases array").clone();
        for (prefix, check) in table {
            let matching: Vec<&Value> = cases
                .iter()
                .filter(|case| case["name"].as_str().is_some_and(|name| name.starts_with(prefix)))
                .collect();
            assert!(!matching.is_empty(), "no vector named {prefix}");
            for case in matching {
                check(case["json"].as_str().expect("json text"));
            }
        }
    }

    #[test]
    fn missing_optional_hello_fields_decode_as_none() {
        let hello: ClientHello = serde_json::from_str(r#"{"clientID":"c","clientName":"p","protocolVersion":20,"wantsPairing":false}"#).unwrap();
        assert_eq!(hello.lost_pairing, None);
        assert_eq!(hello.resume_source, None);

        let server: ServerHello = serde_json::from_str(r#"{"serverID":"s","hostName":"h","protocolVersion":20,"alreadyPaired":true}"#).unwrap();
        assert_eq!(server.pushes_terminal_alerts_while_connected, None);
        assert_eq!(server.mac_addresses, None);
        assert_eq!(server.agent_chat_agents, None);
    }

    #[test]
    fn a_hello_with_the_platform_and_codec_list_round_trips() {
        let json = r#"{"clientID":"c","clientName":"p","protocolVersion":20,"wantsPairing":false,"clientPlatform":"android","videoCodecs":["h264","hevc"]}"#;
        let hello: ClientHello = serde_json::from_str(json).unwrap();
        assert_eq!(hello.client_platform.as_deref(), Some("android"));
        assert_eq!(hello.video_codecs, Some(vec!["h264".to_owned(), "hevc".to_owned()]));
        assert_eq!(serde_json::to_value(&hello).unwrap(), serde_json::from_str::<Value>(json).unwrap());
    }

    #[test]
    fn a_hello_from_an_older_client_has_no_platform_or_codec_list() {
        let json = r#"{"clientID":"c","clientName":"p","protocolVersion":20,"wantsPairing":false}"#;
        let hello: ClientHello = serde_json::from_str(json).unwrap();
        assert_eq!(hello.client_platform, None);
        assert_eq!(hello.video_codecs, None);
    }

    #[test]
    fn a_server_hello_carries_the_host_platform_when_it_is_set() {
        let json = r#"{"serverID":"s","hostName":"h","protocolVersion":20,"alreadyPaired":false,"hostPlatform":"windows"}"#;
        let server: ServerHello = serde_json::from_str(json).unwrap();
        assert_eq!(server.host_platform.as_deref(), Some("windows"));
        assert_eq!(serde_json::to_value(&server).unwrap(), serde_json::from_str::<Value>(json).unwrap());
    }

    #[test]
    fn the_host_version_build_and_system_survive_the_wire() {
        let json = r#"{"serverID":"s","hostName":"h","protocolVersion":21,"alreadyPaired":true,"hostAppVersion":"1.4.2","hostAppBuild":"87","hostSystemVersion":"10.0.22631"}"#;
        let server: ServerHello = serde_json::from_str(json).unwrap();
        assert_eq!(server.host_app_version.as_deref(), Some("1.4.2"));
        assert_eq!(server.host_app_build.as_deref(), Some("87"));
        assert_eq!(server.host_system_version.as_deref(), Some("10.0.22631"));
        assert_eq!(serde_json::to_value(&server).unwrap(), serde_json::from_str::<Value>(json).unwrap());
    }

    #[test]
    fn a_hello_without_the_host_build_fields_sends_no_keys_for_them() {
        let server = ServerHello { server_id: "s".into(), host_name: "h".into(), protocol_version: 21, already_paired: true, ..ServerHello::default() };
        let json = serde_json::to_string(&server).unwrap();
        assert!(!json.contains("hostApp") && !json.contains("hostSystem"), "{json}");
    }

    #[test]
    fn the_capability_flags_the_apple_client_reads_use_apple_names() {
        let json = r#"{"serverID":"s","hostName":"h","protocolVersion":21,"alreadyPaired":true,"supportsVirtualDisplayManagement":true,"supportsDirectInput":true,"supportsStreams":true,"answersPathPings":true,"acceptsClientCandidates":true}"#;
        let server: ServerHello = serde_json::from_str(json).unwrap();
        assert_eq!(
            [server.supports_virtual_display_management, server.supports_direct_input, server.supports_streams, server.answers_path_pings, server.accepts_client_candidates],
            [Some(true); 5]
        );
        assert_eq!(serde_json::to_value(&server).unwrap(), serde_json::from_str::<Value>(json).unwrap());
    }

    #[test]
    fn a_client_hello_carries_the_capability_flags_the_apple_host_reads() {
        let json = r#"{"clientID":"c","clientName":"p","protocolVersion":21,"wantsPairing":false,"takesOver":true,"supportsDirectCandidates":true,"supportsStreams":false,"sessionRef":"r","supportsFrontmostApp":true,"readsAgentThinking":true,"readsWallpaper":true,"acceptsFileOffers":true}"#;
        let hello: ClientHello = serde_json::from_str(json).unwrap();
        assert_eq!(hello.reads_wallpaper, Some(true));
        assert_eq!(hello.accepts_file_offers, Some(true));
        assert_eq!(hello.session_ref.as_deref(), Some("r"));
        assert_eq!(serde_json::to_value(&hello).unwrap(), serde_json::from_str::<Value>(json).unwrap());
    }

    #[test]
    fn unset_optional_fields_are_absent_when_serialised() {
        let hello = ClientHello {
            client_id: "c".into(),
            client_name: "p".into(),
            protocol_version: 20,
            wants_pairing: false,
            resume_source: None,
            lost_pairing: None,
            ..ClientHello::default()
        };
        let value = serde_json::to_value(&hello).unwrap();
        let keys: Vec<&str> = value.as_object().unwrap().keys().map(String::as_str).collect();
        assert_eq!(keys.len(), 4, "only the required keys are written: {keys:?}");
        assert!(value.get("lostPairing").is_none());

        let server = ServerHello {
            server_id: "s".into(),
            host_name: "h".into(),
            protocol_version: 20,
            already_paired: true,
            mac_addresses: None,
            pushes_terminal_alerts_while_connected: None,
            agent_chat_agents: None,
            host_platform: None,
            ..ServerHello::default()
        };
        let value = serde_json::to_value(&server).unwrap();
        assert_eq!(value.as_object().unwrap().len(), 4);
    }

    #[test]
    fn client_state_is_kind_0x23_with_a_background_flag() {
        assert_eq!(MessageKind::from_byte(0x23), Some(MessageKind::ClientState));
        assert_eq!(serde_json::to_string(&ClientStatePayload { background: true }).unwrap(), r#"{"background":true}"#);
        let parsed: ClientStatePayload = serde_json::from_str(r#"{"background":false,"later":1}"#).unwrap();
        assert!(!parsed.background);
    }

    #[test]
    fn a_pinned_key_is_trusted_unless_the_phone_lost_the_pin() {
        assert!(ClientHello::host_treats_as_paired(true, None));
        assert!(ClientHello::host_treats_as_paired(true, Some(false)));
        assert!(!ClientHello::host_treats_as_paired(true, Some(true)));
        assert!(!ClientHello::host_treats_as_paired(false, None));
        assert!(!ClientHello::host_treats_as_paired(false, Some(false)));
        assert!(!ClientHello::host_treats_as_paired(false, Some(true)));
    }
}
