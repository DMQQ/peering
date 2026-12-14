//! The QUIC streams a session carries, one per kind of traffic, so a loss or a large transfer in one never delays another.
//! Mirrors `QuicStreamClass.swift`.

use peering_wire::chunks;
use peering_wire::framing::{Frame, MessageKind};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum StreamClass {
    Control = 0,
    Pulse = 1,
    Terminal = 2,
    Agent = 3,
    Files = 4,
}

impl StreamClass {
    pub const ALL: [StreamClass; 5] = [Self::Control, Self::Pulse, Self::Terminal, Self::Agent, Self::Files];

    /// RFC 9218 urgency: lower goes first. Pings and pongs ahead of control: a pong is a few bytes, and one queued behind a
    /// catalogue picture made the phone end a live session.
    pub fn urgency(self) -> u8 {
        match self {
            Self::Pulse => 0,
            Self::Control => 1,
            Self::Terminal => 3,
            Self::Agent => 4,
            Self::Files => 6,
        }
    }

    /// A transfer shares its turn with others of its urgency instead of finishing first.
    pub fn is_incremental(self) -> bool {
        self == Self::Files
    }

    /// Client initiated unidirectional ids are 2, 6, 10 and so on; server initiated 3, 7, 11.
    pub fn stream_id(self, sent_by_client: bool) -> u64 {
        self as u64 * 4 + if sent_by_client { 2 } else { 3 }
    }

    pub fn from_stream_id(id: u64) -> Option<Self> {
        if id % 4 < 2 {
            return None;
        }
        Self::ALL.get((id / 4) as usize).copied()
    }

    /// Where a frame goes: a stream, or `None` for the kinds that travel as datagrams (picture, sound, direct pointer
    /// input, path pings), which are never retransmitted.
    pub fn of(frame: &Frame) -> Option<Self> {
        match frame.kind {
            MessageKind::VideoFrame
            | MessageKind::AudioFrame
            | MessageKind::DirectCommand
            | MessageKind::PathPing
            | MessageKind::PathPong => None,
            // A clipboard arrives here already in pieces. As datagrams each piece would be split again, and the receiver
            // refuses a chunk of a chunk, so any clipboard over one piece (16 KB) was lost.
            MessageKind::VideoChunk => match chunks::inner_kind(frame) {
                Some(MessageKind::Command | MessageKind::ClipboardContent) => Some(Self::Control),
                _ => None,
            },
            // The stream descriptions too: on the control stream they queued behind the capture catalogue, which a fresh LTE
            // path takes seconds to carry, and the picture waited on them. Every build decodes frames from any stream.
            MessageKind::Ping | MessageKind::Pong | MessageKind::VideoConfig | MessageKind::AudioConfig => Some(Self::Pulse),
            MessageKind::TerminalRequest | MessageKind::TerminalEvent => {
                Some(if is_file_work(&frame.payload) { Self::Files } else { Self::Terminal })
            }
            MessageKind::AgentRequest | MessageKind::AgentEvent | MessageKind::PreviewRequest | MessageKind::PreviewEvent => {
                Some(Self::Agent)
            }
            _ => Some(Self::Control),
        }
    }
}

const FILE_CASES: [&str; 17] = [
    "listDirectory", "readFile", "readRange", "archiveFolder", "beginWrite", "writeChunk", "changeFile", "directory",
    "fileContents", "fileRange", "archiveReady", "transferFailure", "browseFailure", "wroteFile", "writeFailure",
    "fileOperationDone", "fileOperationFailure",
];

/// Terminal enums encode as `{"caseName":{...}}`, so the case is the first key. Read from the bytes: decoding a sixteen
/// kilobyte transfer chunk to learn which stream it goes on would cost more than sending it.
fn is_file_work(payload: &[u8]) -> bool {
    let head = &payload[..payload.len().min(48)];
    if head.len() <= 3 || head[0] != b'{' || head[1] != b'"' {
        return false;
    }
    let Some(end) = head[2..].iter().position(|&byte| byte == b'"') else { return false };
    std::str::from_utf8(&head[2..2 + end]).is_ok_and(|case| FILE_CASES.contains(&case))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn frame(kind: MessageKind, payload: &str) -> Frame {
        Frame::new(kind, payload.as_bytes().to_vec())
    }

    #[test]
    fn ids_match_the_macs_for_each_direction() {
        assert_eq!(StreamClass::Control.stream_id(true), 2);
        assert_eq!(StreamClass::Control.stream_id(false), 3);
        assert_eq!(StreamClass::Pulse.stream_id(true), 6);
        assert_eq!(StreamClass::Files.stream_id(true), 18);
        assert_eq!(StreamClass::Files.stream_id(false), 19);
    }

    #[test]
    fn an_id_maps_back_to_its_class_and_bidirectional_ids_to_none() {
        for class in StreamClass::ALL {
            assert_eq!(StreamClass::from_stream_id(class.stream_id(true)), Some(class));
            assert_eq!(StreamClass::from_stream_id(class.stream_id(false)), Some(class));
        }
        assert_eq!(StreamClass::from_stream_id(0), None);
        assert_eq!(StreamClass::from_stream_id(1), None);
        assert_eq!(StreamClass::from_stream_id(5 * 4 + 2), None);
    }

    #[test]
    fn urgency_puts_pings_before_commands_before_transfers_and_only_files_are_incremental() {
        let urgencies: Vec<u8> = StreamClass::ALL.iter().map(|class| class.urgency()).collect();
        assert_eq!(urgencies, [1, 0, 3, 4, 6]);
        assert!(StreamClass::ALL.iter().all(|class| class.is_incremental() == (*class == StreamClass::Files)));
    }

    #[test]
    fn the_desktop_notices_ride_the_control_stream() {
        for kind in [MessageKind::FrontmostApp, MessageKind::Wallpaper, MessageKind::FileOffer] {
            assert_eq!(StreamClass::of(&Frame::empty(kind)), Some(StreamClass::Control), "{kind:?}");
        }
    }

    #[test]
    fn picture_sound_and_direct_input_never_ride_a_stream() {
        for kind in [MessageKind::VideoFrame, MessageKind::AudioFrame, MessageKind::DirectCommand, MessageKind::PathPing, MessageKind::PathPong] {
            assert_eq!(StreamClass::of(&Frame::empty(kind)), None, "{kind:?}");
        }
    }

    fn chunk_of(inner: MessageKind) -> Frame {
        let mut body = vec![inner as u8, 0, 0, 0, 7, 0, 0, 0, 2];
        body.extend_from_slice(b"piece");
        Frame::new(MessageKind::VideoChunk, body)
    }

    #[test]
    fn a_piece_of_a_clipboard_or_a_command_rides_the_control_stream() {
        assert_eq!(StreamClass::of(&chunk_of(MessageKind::ClipboardContent)), Some(StreamClass::Control));
        assert_eq!(StreamClass::of(&chunk_of(MessageKind::Command)), Some(StreamClass::Control));
    }

    #[test]
    fn a_piece_of_a_picture_or_a_chunk_too_short_to_name_its_kind_stays_a_datagram() {
        assert_eq!(StreamClass::of(&chunk_of(MessageKind::VideoFrame)), None);
        assert_eq!(StreamClass::of(&chunk_of(MessageKind::AudioFrame)), None);
        assert_eq!(StreamClass::of(&Frame::new(MessageKind::VideoChunk, vec![MessageKind::Command as u8; 8])), None);
    }

    #[test]
    fn the_stream_descriptions_ride_the_pulse_stream_not_behind_the_catalogue() {
        assert_eq!(StreamClass::of(&Frame::empty(MessageKind::VideoConfig)), Some(StreamClass::Pulse));
        assert_eq!(StreamClass::of(&Frame::empty(MessageKind::AudioConfig)), Some(StreamClass::Pulse));
        assert_eq!(StreamClass::of(&Frame::empty(MessageKind::Catalog)), Some(StreamClass::Control));
    }

    #[test]
    fn ping_and_pong_share_the_pulse_stream() {
        assert_eq!(StreamClass::of(&Frame::empty(MessageKind::Ping)), Some(StreamClass::Pulse));
        assert_eq!(StreamClass::of(&Frame::empty(MessageKind::Pong)), Some(StreamClass::Pulse));
    }

    #[test]
    fn terminal_frames_split_between_terminal_and_files_by_their_first_key() {
        assert_eq!(StreamClass::of(&frame(MessageKind::TerminalRequest, r#"{"input":{"id":1}}"#)), Some(StreamClass::Terminal));
        assert_eq!(StreamClass::of(&frame(MessageKind::TerminalRequest, r#"{"readFile":{"path":"a"}}"#)), Some(StreamClass::Files));
        assert_eq!(StreamClass::of(&frame(MessageKind::TerminalEvent, r#"{"fileRange":{"id":1}}"#)), Some(StreamClass::Files));
        assert_eq!(StreamClass::of(&frame(MessageKind::TerminalEvent, "not json")), Some(StreamClass::Terminal));
        assert_eq!(StreamClass::of(&frame(MessageKind::TerminalEvent, "{}")), Some(StreamClass::Terminal));
    }

    #[test]
    fn agent_and_preview_frames_share_the_agent_stream() {
        for kind in [MessageKind::AgentRequest, MessageKind::AgentEvent, MessageKind::PreviewRequest, MessageKind::PreviewEvent] {
            assert_eq!(StreamClass::of(&Frame::empty(kind)), Some(StreamClass::Agent), "{kind:?}");
        }
    }

    #[test]
    fn everything_else_including_the_handshake_and_goodbye_goes_on_control() {
        for kind in [
            MessageKind::ClientHello, MessageKind::ServerHello, MessageKind::PairCommit, MessageKind::Command,
            MessageKind::Catalog, MessageKind::Notice, MessageKind::ClientState, MessageKind::Goodbye,
        ] {
            assert_eq!(StreamClass::of(&Frame::empty(kind)), Some(StreamClass::Control), "{kind:?}");
        }
    }
}
