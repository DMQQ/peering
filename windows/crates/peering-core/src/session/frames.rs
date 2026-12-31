//! Reading and writing the handshake's JSON frames.

use peering_wire::framing::{Frame, MessageKind};
use serde::de::DeserializeOwned;
use serde::Serialize;

use super::actions::{CloseReason, SessionAction};
use super::handshake::MAX_CONTROL_PAYLOAD;

/// Checks the kind and size before decoding, so an oversized or misrouted payload never reaches the parser.
pub(super) fn decode_control<T: DeserializeOwned>(frame: &Frame, kind: MessageKind) -> Result<T, CloseReason> {
    if frame.kind != kind {
        return Err(CloseReason::UnexpectedFrame(frame.kind));
    }
    if frame.payload.len() > MAX_CONTROL_PAYLOAD {
        return Err(CloseReason::MalformedPayload(kind));
    }
    serde_json::from_slice(&frame.payload).map_err(|_| CloseReason::MalformedPayload(kind))
}

pub(super) fn send_json<T: Serialize>(out: &mut Vec<SessionAction>, kind: MessageKind, value: &T) {
    // Protocol messages hold only strings, numbers, bools, options and byte arrays, which always serialise.
    // Every message type here is a derived Serialize with string keys, so what a peer sent cannot make it fail.
    let payload = serde_json::to_vec(value).expect("protocol messages always serialise to JSON");
    out.push(SessionAction::Send(Frame::new(kind, payload)));
}
