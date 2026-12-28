//! Peering's frame protocol over one QUIC connection: each frame goes on its class's stream, or as datagrams for picture,
//! sound and direct input. Sans-IO like [`Connection`]. Mirrors `QuicSession.swift`.

use std::collections::HashMap;

use peering_wire::chunks::{self, Reassembler, MAX_REASSEMBLED, PARITY_GROUP_SIZE};
use peering_wire::framing::{Frame, FrameDecoder, FramingError, MessageKind, MAX_FRAME_LENGTH};

use crate::connection::{Connection, PathEvent};
use crate::stream_class::StreamClass;

/// A stream carried bytes that are not frames: the peer is not speaking this protocol.
#[derive(Debug, thiserror::Error, PartialEq, Eq)]
#[error("a stream carried bytes that are not frames: {0}")]
pub struct NotFrames(pub FramingError);

pub struct Session {
    pub connection: Connection,
    is_client: bool,
    decoders: HashMap<u64, FrameDecoder>,
    frame_limit: u32,
    /// Bytes quiche has not taken yet (flow control, or the congestion window), in order.
    unsent: HashMap<u64, Vec<u8>>,
    prioritised: Vec<u64>,
    reassembler: Reassembler,
    chunk_frame_id: u32,
    path_events: Vec<PathEvent>,
    /// Parity chunks per this many picture chunks; the sender lowers it as measured loss rises.
    pub parity_group: usize,
}

impl Session {
    pub fn new(connection: Connection) -> Self {
        let is_client = !connection.is_server();
        Self {
            connection,
            is_client,
            decoders: HashMap::new(),
            frame_limit: MAX_FRAME_LENGTH,
            unsent: HashMap::new(),
            prioritised: Vec::new(),
            reassembler: Reassembler::new(MAX_REASSEMBLED),
            chunk_frame_id: 0,
            path_events: Vec::new(),
            parity_group: PARITY_GROUP_SIZE,
        }
    }

    /// The largest frame any stream will buffer, and the largest a picture or clipboard is put together from datagram chunks
    /// (up to the reassembly limit). Lowering it applies to streams already open.
    pub fn set_frame_limit(&mut self, limit: u32) {
        self.frame_limit = limit;
        self.reassembler.set_max_reassembled((limit as usize).min(MAX_REASSEMBLED));
        for decoder in self.decoders.values_mut() {
            decoder.set_limit(limit);
        }
    }

    /// Queues a frame. False only when a datagram could not be queued; it is dropped, as a lost one would be.
    pub fn send(&mut self, frame: &Frame) -> bool {
        let Some(class) = StreamClass::of(frame) else { return self.send_as_datagrams(frame) };
        let stream = class.stream_id(self.is_client);
        self.unsent.entry(stream).or_default().extend_from_slice(&frame.encode());
        self.write_unsent_stream(stream);
        // After the write: quiche refuses a priority for a stream its first write has not created.
        if !self.prioritised.contains(&stream) && self.connection.set_priority(stream, class.urgency(), class.is_incremental()) {
            self.prioritised.push(stream);
        }
        true
    }

    /// Retries what quiche held back, most urgent stream first: it takes new stream data only up to what the congestion
    /// window allows, so whichever stream asks first gets the room. Retried in map order, a file transfer takes the room and
    /// holds a command back for the whole transfer.
    pub fn write_unsent(&mut self) {
        let mut streams: Vec<u64> = self.unsent.keys().copied().collect();
        streams.sort_by_key(|stream| StreamClass::from_stream_id(*stream).map_or(u8::MAX, StreamClass::urgency));
        for stream in streams {
            self.write_unsent_stream(stream);
        }
    }

    /// Bytes queued on streams that quiche has not taken yet.
    pub fn unsent_bytes(&self) -> usize {
        self.unsent.values().map(Vec::len).sum()
    }

    fn write_unsent_stream(&mut self, stream: u64) {
        let Some(pending) = self.unsent.get_mut(&stream) else { return };
        let taken = self.connection.send_on_stream(stream, pending);
        pending.drain(..taken);
        if pending.is_empty() {
            self.unsent.remove(&stream);
        }
    }

    fn send_as_datagrams(&mut self, frame: &Frame) -> bool {
        let limit = self.connection.max_datagram_payload().unwrap_or(1200);
        let whole = frame.encode();
        if whole.len() <= limit {
            return self.connection.send_datagram(&whole);
        }
        self.chunk_frame_id = self.chunk_frame_id.wrapping_add(1);
        // A parity chunk's own header is 13 bytes and the frame around it 5; the rest of the datagram is its body.
        let body = limit.saturating_sub(5 + chunks::HEADER_SIZE + chunks::PARITY_PREFIX_SIZE);
        let pieces = chunks::encode_with_parity(frame.kind, &frame.payload, self.chunk_frame_id, body, self.parity_group);
        let mut all_queued = true;
        for piece in pieces {
            if !self.connection.send_datagram(&piece.encode()) {
                all_queued = false;
            }
        }
        all_queued
    }

    fn note_path_events(&mut self) {
        let events = self.connection.path_events();
        self.path_events.extend(events);
    }

    /// Path changes noted since the last call.
    pub fn take_path_events(&mut self) -> Vec<PathEvent> {
        self.note_path_events();
        std::mem::take(&mut self.path_events)
    }

    /// Every whole frame that arrived since the last call, streams first.
    pub fn take_frames(&mut self) -> Result<Vec<Frame>, NotFrames> {
        self.connection.top_up_spare_connection_ids();
        self.note_path_events();
        let mut frames = Vec::new();
        for read in self.connection.read_streams() {
            if StreamClass::from_stream_id(read.stream).is_none() {
                continue;
            }
            let limit = self.frame_limit;
            let decoder = self.decoders.entry(read.stream).or_insert_with(|| FrameDecoder::with_limit(limit));
            decoder.push(&read.bytes);
            while let Some(frame) = decoder.next_known_frame().map_err(NotFrames)? {
                frames.push(frame);
            }
        }
        for datagram in self.connection.read_datagrams() {
            let mut decoder = FrameDecoder::new();
            decoder.push(&datagram);
            // A datagram that is not a frame is dropped: it cannot be repaired, and nothing waits on it.
            let Ok(Some(frame)) = decoder.next_frame() else { continue };
            if frame.kind == MessageKind::VideoChunk {
                if let Ok(Some(whole)) = self.reassembler.ingest(&frame) {
                    frames.push(whole);
                }
            } else {
                frames.push(frame);
            }
        }
        Ok(frames)
    }
}

#[cfg(test)]
#[path = "session_tests.rs"]
mod tests;
