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
    /// The client steps over a frame kind, a message case or an enum value it has no name for. Absent reads as no.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub skips_unknown_messages: Option<bool>,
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
    /// The host reads `quitApplication`. Absent reads as no: an older host cannot decode the command.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub quits_applications: Option<bool>,
    /// The host unpairs a phone that sends the `Unpair` kind. Absent reads as no: an older host does not know the kind.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub unpairs_on_request: Option<bool>,
    /// The host app's version, so a report from the field names the build on the other end.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub host_app_version: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub host_app_build: Option<String>,
    /// The host's operating system version, such as `10.0.22631`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub host_system_version: Option<String>,
    /// The host steps over a frame kind, a message case or an enum value it has no name for. Absent reads as no: such a
    /// host ends the session on one, so a new command or kind goes to it only behind a capability flag.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub skips_unknown_messages: Option<bool>,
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
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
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
    /// Set with a system prompt the picture does not show: the display it is on.
    #[serde(default, rename = "promptDisplayID", skip_serializing_if = "Option::is_none")]
    pub prompt_display_id: Option<u32>,
    /// Set with a system prompt the picture does not show: its words, so the phone can say what the password approves.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub prompt_text: Option<String>,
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
    /// Another phone is using the host. The client may offer to take over.
    pub const ANOTHER_DEVICE_CODE: &'static str = "anotherDevice";
    /// Every failure a client has no special answer for.
    pub const SESSION_CODE: &'static str = "session";

    /// The frame that tells a client hosting stopped, so it ends instead of reconnecting in a loop.
    pub fn host_stopped_frame() -> Frame {
        let payload = Self { code: Self::HOST_STOPPED_CODE.to_owned(), message: "Hosting stopped on this PC.".to_owned() };
        // Derived Serialize over strings.
        Frame::new(MessageKind::Error, serde_json::to_vec(&payload).expect("an error payload always serialises"))
    }
}

#[cfg(test)]
#[path = "handshake_tests.rs"]
mod tests;
