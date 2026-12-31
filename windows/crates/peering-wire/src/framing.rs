//! Length prefixed frames: `u32 length (kind + payload)`, `u8 kind`, payload. See docs/protocol.md section 3.

use thiserror::Error;

pub const MAX_FRAME_LENGTH: u32 = 16 * 1024 * 1024;
/// Control frames before a peer has proved who it is are hellos and pairing steps, a few hundred bytes each.
pub const UNPROVEN_PEER_FRAME_LIMIT: u32 = 64 * 1024;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
#[repr(u8)]
pub enum MessageKind {
    ConnectionRole = 0x01,
    ClientHello = 0x02,
    ServerHello = 0x03,
    PairConfirm = 0x04,
    PairResult = 0x05,
    Command = 0x06,
    Catalog = 0x07,
    SetCaptureSource = 0x08,
    VideoConfig = 0x09,
    VideoFrame = 0x0A,
    Ping = 0x0B,
    Pong = 0x0C,
    Error = 0x0D,
    PairCommit = 0x0E,
    PairReveal = 0x0F,
    Notice = 0x10,
    ClipboardContent = 0x11,
    AudioConfig = 0x13,
    AudioFrame = 0x14,
    TerminalRequest = 0x15,
    TerminalEvent = 0x16,
    VideoChunk = 0x17,
    VideoTransport = 0x18,
    VideoKeyRequest = 0x19,
    VideoKey = 0x1A,
    DirectProbe = 0x1B,
    TextFocus = 0x1C,
    FieldState = 0x1D,
    AgentRequest = 0x1E,
    AgentEvent = 0x1F,
    PreviewRequest = 0x20,
    PreviewEvent = 0x21,
    PointerReport = 0x22,
    ClientState = 0x23,
    ActivityToken = 0x24,
    DirectCommand = 0x25,
    DirectCandidates = 0x26,
    ControlPipe = 0x27,
    Stream = 0x28,
    Goodbye = 0x29,
    /// The host's frontmost application changed. JSON `FrontmostApp`. Sent only to a client that set `supports_frontmost_app`.
    FrontmostApp = 0x2A,
    /// A ping on the datagram path, not a stream: its answer proves the route both ways whatever a stream is waiting on.
    /// Payload as `Ping`. Sent only to a host that set `ServerHello::answers_path_pings`.
    PathPing = 0x2B,
    /// The answer to `PathPing`, carrying its payload back, also as a datagram.
    PathPong = 0x2C,
    /// The desktop wallpaper, small, as raw JPEG bytes. Sent once a session is authorised, only to a client that set `reads_wallpaper`.
    Wallpaper = 0x2D,
    /// A file someone on this PC sent to the phone. JSON `FileOffer`. Sent only to a client that set `accepts_file_offers`.
    FileOffer = 0x2E,
    /// The Mac's stream and power settings. JSON. Sent only to a client that set `reads_host_settings`.
    HostSettings = 0x2F,
    /// Carries nothing. The person pressed Forget on the phone, so the host unpairs it too. Sent only to a host that set
    /// `ServerHello::unpairs_on_request`.
    Unpair = 0x30,
}

impl MessageKind {
    pub fn from_byte(byte: u8) -> Option<Self> {
        use MessageKind::*;
        Some(match byte {
            0x01 => ConnectionRole,
            0x02 => ClientHello,
            0x03 => ServerHello,
            0x04 => PairConfirm,
            0x05 => PairResult,
            0x06 => Command,
            0x07 => Catalog,
            0x08 => SetCaptureSource,
            0x09 => VideoConfig,
            0x0A => VideoFrame,
            0x0B => Ping,
            0x0C => Pong,
            0x0D => Error,
            0x0E => PairCommit,
            0x0F => PairReveal,
            0x10 => Notice,
            0x11 => ClipboardContent,
            0x13 => AudioConfig,
            0x14 => AudioFrame,
            0x15 => TerminalRequest,
            0x16 => TerminalEvent,
            0x17 => VideoChunk,
            0x18 => VideoTransport,
            0x19 => VideoKeyRequest,
            0x1A => VideoKey,
            0x1B => DirectProbe,
            0x1C => TextFocus,
            0x1D => FieldState,
            0x1E => AgentRequest,
            0x1F => AgentEvent,
            0x20 => PreviewRequest,
            0x21 => PreviewEvent,
            0x22 => PointerReport,
            0x23 => ClientState,
            0x24 => ActivityToken,
            0x25 => DirectCommand,
            0x26 => DirectCandidates,
            0x27 => ControlPipe,
            0x28 => Stream,
            0x29 => Goodbye,
            0x2A => FrontmostApp,
            0x2B => PathPing,
            0x2C => PathPong,
            0x2D => Wallpaper,
            0x2E => FileOffer,
            0x2F => HostSettings,
            0x30 => Unpair,
            _ => return None,
        })
    }
}

/// Which stream a connection carries; the payload of the first frame on every connection.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ConnectionRole {
    Control = 1,
    Video = 2,
}

impl ConnectionRole {
    pub fn from_byte(byte: u8) -> Option<Self> {
        match byte {
            1 => Some(Self::Control),
            2 => Some(Self::Video),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Frame {
    pub kind: MessageKind,
    pub payload: Vec<u8>,
}

impl Frame {
    pub fn new(kind: MessageKind, payload: Vec<u8>) -> Self {
        Self { kind, payload }
    }

    pub fn empty(kind: MessageKind) -> Self {
        Self::new(kind, Vec::new())
    }

    pub fn encode(&self) -> Vec<u8> {
        encode(self.kind, &self.payload)
    }
}

#[derive(Debug, Error, PartialEq, Eq)]
pub enum FramingError {
    #[error("frame of {declared} bytes exceeds the limit")]
    FrameTooLarge { declared: u32 },
    #[error("frame with zero length")]
    ZeroLength,
    #[error("unknown message kind {0:#04x}")]
    UnknownKind(u8),
}

pub fn encode(kind: MessageKind, payload: &[u8]) -> Vec<u8> {
    let length = payload.len() as u32 + 1;
    let mut out = Vec::with_capacity(5 + payload.len());
    out.extend_from_slice(&length.to_be_bytes());
    out.push(kind as u8);
    out.extend_from_slice(payload);
    out
}

/// Accumulates bytes from any read size and yields whole frames. The declared length is checked before the payload is buffered.
#[derive(Debug)]
pub struct FrameDecoder {
    buffer: Vec<u8>,
    read: usize,
    limit: u32,
}

impl Default for FrameDecoder {
    fn default() -> Self {
        Self::with_limit(MAX_FRAME_LENGTH)
    }
}

impl FrameDecoder {
    pub fn new() -> Self {
        Self::default()
    }

    /// A decoder that refuses a frame declared larger than `limit`, before buffering any of it.
    pub fn with_limit(limit: u32) -> Self {
        Self { buffer: Vec::new(), read: 0, limit }
    }

    /// Applies from the next frame on, and to one already partly buffered.
    pub fn set_limit(&mut self, limit: u32) {
        self.limit = limit;
    }

    pub fn buffered(&self) -> usize {
        self.buffer.len() - self.read
    }

    pub fn push(&mut self, bytes: &[u8]) {
        self.buffer.extend_from_slice(bytes);
    }

    pub fn next_frame(&mut self) -> Result<Option<Frame>, FramingError> {
        let Some(total) = self.whole_frame_size()? else { return Ok(None) };
        let raw_kind = self.buffer[self.read + 4];
        let kind = MessageKind::from_byte(raw_kind).ok_or(FramingError::UnknownKind(raw_kind))?;
        Ok(Some(self.take(kind, total)))
    }

    /// As `next_frame`, for what a peer sent: a frame of a kind this build has no name for is stepped over, since a newer
    /// peer may send one. The length limits hold for it too.
    pub fn next_known_frame(&mut self) -> Result<Option<Frame>, FramingError> {
        loop {
            let Some(total) = self.whole_frame_size()? else { return Ok(None) };
            if let Some(kind) = MessageKind::from_byte(self.buffer[self.read + 4]) {
                return Ok(Some(self.take(kind, total)));
            }
            self.read += total;
            self.compact();
        }
    }

    /// The size of the frame at the front with its length prefix, or `None` until all of it has arrived.
    fn whole_frame_size(&mut self) -> Result<Option<usize>, FramingError> {
        let available = &self.buffer[self.read..];
        if available.len() < 4 {
            self.compact();
            return Ok(None);
        }
        let length = u32::from_be_bytes([available[0], available[1], available[2], available[3]]);
        if length == 0 {
            return Err(FramingError::ZeroLength);
        }
        if length > self.limit {
            return Err(FramingError::FrameTooLarge { declared: length });
        }
        let total = 4 + length as usize;
        if available.len() < total {
            self.compact();
            return Ok(None);
        }
        Ok(Some(total))
    }

    fn take(&mut self, kind: MessageKind, total: usize) -> Frame {
        let payload = self.buffer[self.read + 5..self.read + total].to_vec();
        self.read += total;
        self.compact();
        Frame { kind, payload }
    }

    fn compact(&mut self) {
        if self.read == self.buffer.len() {
            self.buffer.clear();
            self.read = 0;
        } else if self.read >= 64 * 1024 && self.read * 2 >= self.buffer.len() {
            self.buffer.drain(..self.read);
            self.read = 0;
        }
    }
}

#[cfg(test)]
#[path = "framing_tests.rs"]
mod tests;
