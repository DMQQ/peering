//! The client's video requests on the control connection: the key for the relayed lane, and moving the picture between the
//! relayed lane and the control connection. Both are answered where the request arrives, so neither waits on the pump.

use peering_core::video::intent::VideoIntent;
use peering_core::video::lane::lowest_ceiling_kbps;
use peering_wire::fallback::HostAnswer;
use peering_wire::framing::Frame;
use peering_wire::handshake::VideoTransportRequest;

use super::connection::{Connection, Flow};
use super::random::SystemRandomSource;
use super::shared::HostState;

impl Connection {
    /// Grants this session's relayed lane its key. A session without a running lane is not granted one, so the picture stays
    /// on the control connection instead of going to a lane that cannot send it.
    pub(super) fn answer_video_key(&mut self) -> Flow {
        let grant = {
            let mut guard = self.shared.lock();
            guard
                .sessions
                .get_mut(&self.session_id)
                .filter(|slot| slot.has_relay_lane())
                .map(|slot| slot.lane.answer_key_request(&mut SystemRandomSource))
        };
        match grant {
            Some(Ok(frame)) => {
                self.send(frame);
                Flow::Open
            }
            // Without a grant the client waits for a key that never comes, so the connection ends and it reconnects.
            Some(Err(_)) => Flow::Closed,
            None => Flow::Open,
        }
    }

    /// Moves the picture to the control connection or back. A request the lane declines is not answered: the client repeats
    /// its request after a silence, which is how it learns the host is still refusing.
    pub(super) fn answer_video_transport(&mut self, frame: &Frame) -> Flow {
        let Ok(request) = serde_json::from_slice::<VideoTransportRequest>(&frame.payload) else {
            return Flow::Open;
        };
        let now = self.now();
        let mut guard = self.shared.lock();
        if let Some(slot) = guard.sessions.get_mut(&self.session_id) {
            let answer = slot.lane.handle_transport_request(&request, now);
            guard.refresh_bitrate_ceiling();
            // The decoder on the new lane has no description and no picture, and a still screen encodes nothing on its own.
            if answer == HostAnswer::Serve {
                guard.video.request(VideoIntent::Resync);
            }
        }
        Flow::Open
    }
}

impl HostState {
    /// Records what a session's link carries the picture at, and lets the encoder follow the lowest of them.
    pub fn set_link_cap(&mut self, session: u64, cap_kbps: Option<u32>) {
        if let Some(slot) = self.sessions.get_mut(&session) {
            slot.link_cap_kbps = cap_kbps;
            self.refresh_bitrate_ceiling();
        }
    }

    pub fn set_audio_wanted(&mut self, session: u64, wanted: bool) {
        if let Some(slot) = self.sessions.get_mut(&session) {
            slot.audio_wanted = wanted;
        }
    }

    /// One encoder serves every session, so it runs at the lowest ceiling any of them needs. A session that left no longer
    /// counts, and neither does one whose picture is back on the primary lane.
    pub fn refresh_bitrate_ceiling(&mut self) {
        let ceiling = lowest_ceiling_kbps(self.sessions.values().flat_map(|slot| [slot.lane.bitrate_ceiling_kbps(), slot.link_cap_kbps]));
        self.video.request(VideoIntent::SetBitrateCeiling(ceiling));
    }
}
