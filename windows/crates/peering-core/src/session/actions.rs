//! What a session asks its caller to do. The state machine decides; the caller sends, shows and forwards.

use peering_wire::command::RemoteCommand;
use peering_wire::framing::{Frame, MessageKind};
use peering_wire::handshake::ErrorPayload;

#[derive(Debug, Clone, PartialEq)]
pub enum SessionAction {
    Send(Frame),
    Emit(HostEvent),
    /// The client may now receive catalogue, video and commands.
    Authorized,
    /// A frame on an authorised session, for the command dispatcher.
    ForwardFrame(Frame),
    ForwardCommand(RemoteCommand),
    /// The connection carries video. It needs an authorised control session for the same client.
    VideoConnection,
    RequestApproval { client_name: String },
    Close(CloseReason),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum HostEvent {
    ClientConnected {
        client_id: String,
        client_name: String,
        via_relay: bool,
    },
    PairingCode {
        code: String,
        secret: Vec<u8>,
        client_name: String,
        via_relay: bool,
    },
    PairingCompleted {
        client_name: String,
        accepted: bool,
    },
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum CloseReason {
    UnexpectedFrame(MessageKind),
    MalformedPayload(MessageKind),
    ProtocolMismatch { client: u16, host: u16 },
    MalformedHello,
    NoPeerKey,
    ClientKeyMismatch { client_id: String },
    PairedDevicesUnreadable,
    /// Another phone is using this PC and this one did not ask to take over, or may not.
    AnotherDeviceConnected,
    CommitmentMismatch,
    /// The client or the Mac refused the pairing. The refusal was already sent to the client.
    PairingRejected,
    PairingNotSaved,
    /// The operating system's generator failed, so the pairing values would be predictable.
    RandomSourceFailed,
}

impl CloseReason {
    /// What the phone is told before the connection closes, for the refusals it can act on. The others close without a word.
    pub(super) fn refusal(&self) -> Option<ErrorPayload> {
        match self {
            Self::PairedDevicesUnreadable => Some(ErrorPayload {
                code: ErrorPayload::SESSION_CODE.to_owned(),
                message: "This PC could not read its paired devices, so it cannot check this one.".to_owned(),
            }),
            Self::AnotherDeviceConnected => Some(ErrorPayload {
                code: ErrorPayload::ANOTHER_DEVICE_CODE.to_owned(),
                message: "Another device is already connected to this PC. Disconnect it first.".to_owned(),
            }),
            _ => None,
        }
    }
}
