//! What a phone reads from its host, one frame at a time: the caller judges each frame before the next is looked at, so the cap
//! on a host that has proved nothing can be lifted in the very frame that proves it. `Session::take_frames` reads everything that
//! arrived under one cap, and refuses the catalogue a paired host sends in the same packet as its hello.

use std::collections::{BTreeMap, VecDeque};

use peering_quic::connection::Connection;
use peering_quic::stream_class::StreamClass;
use peering_wire::chunks::{Reassembler, MAX_REASSEMBLED};
use peering_wire::framing::{Frame, FrameDecoder, FramingError, MessageKind};

pub struct FrameReader {
    /// By stream id, so the control stream is read ahead of the others.
    decoders: BTreeMap<u64, FrameDecoder>,
    datagrams: VecDeque<Vec<u8>>,
    reassembler: Reassembler,
    frame_limit: u32,
}

impl FrameReader {
    pub fn new(frame_limit: u32) -> Self {
        let mut reader =
            Self { decoders: BTreeMap::new(), datagrams: VecDeque::new(), reassembler: Reassembler::new(MAX_REASSEMBLED), frame_limit };
        reader.set_frame_limit(frame_limit);
        reader
    }

    /// The largest frame a stream may buffer or datagram chunks may be put together into. It binds the next frame read.
    pub fn set_frame_limit(&mut self, limit: u32) {
        self.frame_limit = limit;
        self.reassembler.set_max_reassembled((limit as usize).min(MAX_REASSEMBLED));
        for decoder in self.decoders.values_mut() {
            decoder.set_limit(limit);
        }
    }

    /// The next whole frame: streams first, then datagrams. What is not read stays with quiche, whose window then holds the host back.
    pub fn next(&mut self, connection: &mut Connection) -> Result<Option<Frame>, FramingError> {
        for read in connection.read_streams() {
            if StreamClass::from_stream_id(read.stream).is_none() {
                continue;
            }
            let limit = self.frame_limit;
            self.decoders.entry(read.stream).or_insert_with(|| FrameDecoder::with_limit(limit)).push(&read.bytes);
        }
        for decoder in self.decoders.values_mut() {
            if let Some(frame) = decoder.next_known_frame()? {
                return Ok(Some(frame));
            }
        }
        self.datagrams.extend(connection.read_datagrams());
        while let Some(datagram) = self.datagrams.pop_front() {
            let mut decoder = FrameDecoder::new();
            decoder.push(&datagram);
            // A datagram that is not a frame is dropped: it cannot be repaired, and nothing waits on it.
            let Ok(Some(frame)) = decoder.next_frame() else { continue };
            if frame.kind != MessageKind::VideoChunk {
                return Ok(Some(frame));
            }
            if let Ok(Some(whole)) = self.reassembler.ingest(&frame) {
                return Ok(Some(whole));
            }
        }
        Ok(None)
    }
}
