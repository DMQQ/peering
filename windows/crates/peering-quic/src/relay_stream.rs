//! The relay's TCP carrier for QUIC packets, for a network that blocks UDP to the relay. This end presents its relay token
//! once on the TCP connection, then each direction is a run of frames: a two byte big-endian length and that many bytes.
//! An empty frame from this end is a bare-token bind. Mirrors `apple/RemoteCore/Sources/RemoteCore/Quic/RelayStreamFrames.swift`
//! and `QuicEndpoint+RelayStream.swift`; the sockets and the timer stay with the caller, as they do for the rest of the crate.

/// Sent after the token, in place of a QUIC packet, to ask whether UDP reaches the relay.
pub const PING: &[u8; 8] = b"PEERPING";
/// What the relay answers with, from the same address it was asked at.
pub const PONG: &[u8; 8] = b"PEERPONG";

/// Moments after the relayed session starts when a ping goes out.
pub const PING_AT_SECONDS: [f64; 3] = [0.0, 0.4, 0.8];
/// With no answer and nothing else heard from the relay by then, UDP to it is taken as blocked.
pub const DECIDE_AT_SECONDS: f64 = 1.5;

/// One packet as a frame. A packet past 65535 bytes is cut, which no QUIC packet is.
pub fn frame(packet: &[u8]) -> Vec<u8> {
    let length = u16::try_from(packet.len()).unwrap_or(u16::MAX);
    let mut framed = Vec::with_capacity(2 + usize::from(length));
    framed.extend_from_slice(&length.to_be_bytes());
    framed.extend_from_slice(&packet[..usize::from(length)]);
    framed
}

/// Collects bytes as TCP delivers them and hands back each frame once it is whole.
#[derive(Debug, Default)]
pub struct Decoder {
    pending: Vec<u8>,
}

impl Decoder {
    pub fn append(&mut self, bytes: &[u8]) -> Vec<Vec<u8>> {
        self.pending.extend_from_slice(bytes);
        let mut frames = Vec::new();
        let mut start = 0;
        while self.pending.len() - start >= 2 {
            let length = usize::from(u16::from_be_bytes([self.pending[start], self.pending[start + 1]]));
            let end = start + 2 + length;
            if self.pending.len() < end {
                break;
            }
            frames.push(self.pending[start + 2..end].to_vec());
            start = end;
        }
        self.pending.drain(..start);
        frames
    }
}

/// What to do about a relay that may be blocking UDP.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Reachability {
    /// Not decided yet.
    Waiting,
    /// UDP reaches the relay.
    Udp,
    /// UDP to the relay is blocked: carry the packets over its TCP port.
    CarryOverTcp,
}

/// The reachability check of a relayed session: three pings over UDP, then a decision. The caller sends a ping each time
/// `ping_due` says so, reports what it hears, and asks `verdict` on the timer.
#[derive(Debug)]
pub struct ReachabilityProbe {
    started_at: f64,
    pings_sent: usize,
    answered: bool,
    heard_anything: bool,
}

impl ReachabilityProbe {
    pub fn start(now: f64) -> Self {
        Self { started_at: now, pings_sent: 0, answered: false, heard_anything: false }
    }

    /// True once for each ping that has come due and not been sent.
    pub fn ping_due(&mut self, now: f64) -> bool {
        if self.answered || self.pings_sent >= PING_AT_SECONDS.len() || now - self.started_at < PING_AT_SECONDS[self.pings_sent] {
            return false;
        }
        self.pings_sent += 1;
        true
    }

    /// The relay's pong arrived.
    pub fn answered(&mut self) {
        self.answered = true;
    }

    /// Any other packet came from the relay. A relay too old to answer a ping still forwards the Mac's packets, and those
    /// show UDP works.
    pub fn heard_from_relay(&mut self) {
        self.heard_anything = true;
    }

    pub fn verdict(&self, now: f64) -> Reachability {
        if self.answered || self.heard_anything {
            Reachability::Udp
        } else if now - self.started_at >= DECIDE_AT_SECONDS {
            Reachability::CarryOverTcp
        } else {
            Reachability::Waiting
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_framed_packet_is_decoded_back_to_the_packet() {
        let mut decoder = Decoder::default();
        assert_eq!(decoder.append(&frame(b"hello")), vec![b"hello".to_vec()]);
    }

    #[test]
    fn a_length_is_two_bytes_big_endian() {
        assert_eq!(frame(&[7; 300])[..2], [1, 44]);
    }

    #[test]
    fn a_frame_split_across_reads_is_held_until_it_is_whole() {
        let mut decoder = Decoder::default();
        let framed = frame(b"split across reads");
        assert!(decoder.append(&framed[..1]).is_empty());
        assert!(decoder.append(&framed[1..9]).is_empty());
        assert_eq!(decoder.append(&framed[9..]), vec![b"split across reads".to_vec()]);
    }

    #[test]
    fn several_frames_in_one_read_come_out_in_order_and_an_empty_one_is_kept() {
        let mut decoder = Decoder::default();
        let mut bytes = frame(b"one");
        bytes.extend(frame(b""));
        bytes.extend(frame(b"three"));
        bytes.extend_from_slice(&frame(b"unfinished")[..4]);
        assert_eq!(decoder.append(&bytes), vec![b"one".to_vec(), Vec::new(), b"three".to_vec()]);
    }

    #[test]
    fn a_packet_past_the_length_field_is_cut_rather_than_corrupting_the_stream() {
        let framed = frame(&vec![1; 70_000]);
        assert_eq!(framed.len(), 2 + 65_535);
        assert_eq!(framed[..2], [255, 255]);
    }

    #[test]
    fn the_probe_sends_three_pings_at_their_moments_and_no_more() {
        let mut probe = ReachabilityProbe::start(10.0);
        assert!(probe.ping_due(10.0));
        assert!(!probe.ping_due(10.1));
        assert!(probe.ping_due(10.4));
        assert!(!probe.ping_due(10.7));
        assert!(probe.ping_due(10.8));
        assert!(!probe.ping_due(12.0));
    }

    #[test]
    fn a_late_timer_still_sends_each_ping_once() {
        let mut probe = ReachabilityProbe::start(0.0);
        let sent = (0..6).filter(|_| probe.ping_due(5.0)).count();
        assert_eq!(sent, 3);
    }

    #[test]
    fn a_relay_that_never_answers_nor_sends_anything_moves_the_session_to_tcp_at_one_and_a_half_seconds() {
        let probe = ReachabilityProbe::start(0.0);
        assert_eq!(probe.verdict(1.4), Reachability::Waiting);
        assert_eq!(probe.verdict(1.5), Reachability::CarryOverTcp);
    }

    #[test]
    fn a_pong_keeps_the_session_on_udp_and_stops_the_pings() {
        let mut probe = ReachabilityProbe::start(0.0);
        assert!(probe.ping_due(0.0));
        probe.answered();
        assert!(!probe.ping_due(0.5));
        assert_eq!(probe.verdict(2.0), Reachability::Udp);
    }

    #[test]
    fn a_relay_too_old_to_pong_that_forwards_the_macs_packets_keeps_udp() {
        let mut probe = ReachabilityProbe::start(0.0);
        probe.heard_from_relay();
        assert_eq!(probe.verdict(3.0), Reachability::Udp);
    }
}
