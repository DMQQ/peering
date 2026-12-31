//! One control or video connection. Bytes are framed here, the core's session decides what each frame means, and the
//! actions it returns are applied here: sent, shown to the pairing service, or used to end the connection.

use std::sync::Arc;
use std::time::Duration;

use peering_core::pairing::ApprovalDecision;
use peering_core::ports::link::LinkControl;
use peering_core::video::parity_governor::ParityGovernor;
use peering_core::video::rate_governor::{RateGovernor, Reading};
use peering_core::session::deps::{HostDeps, Random};
use peering_core::session::handshake::{HostConfig, HostSession};
use peering_core::session::liveness::{counts_as_life, LivenessTracker};
use peering_wire::chunks::Reassembler;
use peering_wire::framing::{Frame, FrameDecoder, MAX_FRAME_LENGTH, UNPROVEN_PEER_FRAME_LIMIT};
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt};
use tokio::sync::broadcast;
use tokio::task::spawn_local;
use tokio::time::interval;

mod actions;
mod lifecycle;
mod register;

use super::admission::SingleDeviceAdmission;
use super::outbound::{outbound, FrameSender, OutboundReceiver};
use super::pre_auth::PreAuthPermit;
use super::preview_proxy::PreviewTransfers;
use super::random::SystemRandomSource;
use super::shared::Shared;
use super::{HostProfile, PeerInfo};

const READ_CHUNK_BYTES: usize = 16 * 1024;
const TICK: Duration = Duration::from_secs(1);
/// How often the picture's bitrate is set from what the link is measured to carry.
const GOVERNOR_TICK: Duration = Duration::from_millis(500);
/// Where a new QUIC session starts, before its link is measured: 12 Mbit/s flooded a phone network for the first seconds of every relayed session. A fast link's capacity estimate lifts it within a second.
const GOVERNOR_STARTING_KBPS: u32 = 3_000;
/// The most the governor lets a link carry; what the person asked for caps the encoder below it.
const GOVERNOR_CEILING_KBPS: u32 = 80_000;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(super) enum Flow {
    Open,
    Closed,
}

pub(super) struct Connection {
    pub(super) shared: Shared,
    pub(super) profile: Arc<HostProfile>,
    pub(super) peer: PeerInfo,
    pub(super) outbound: FrameSender,
    pub(super) session: HostSession,
    pub(super) session_id: u64,
    pub(super) liveness: LivenessTracker,
    /// What the client's hello declared, which decides the events it may be sent.
    pub(super) video_for_session: Option<u64>,
    pub(super) registered: bool,
    /// Clipboard commands too large for one frame arrive in chunks, which this puts back together.
    pub(super) clipboard_chunks: Reassembler,
    pub(super) clipboard_frame_id: u32,
    /// Held until the connection is authorised or turns out to be a video connection.
    pub(super) pre_auth: Option<PreAuthPermit>,
    pub(super) previews: PreviewTransfers,
    /// The transport's measurements and parity control, for a QUIC session.
    pub(super) link: Option<Arc<dyn LinkControl>>,
    pub(super) governor: Option<RateGovernor>,
    pub(super) parity: ParityGovernor,
    /// Sent once the session is authorised and not before: a stranger has no business knowing this network's layout.
    pub(super) after_authorisation: Vec<Frame>,
}

/// Serves one connection until the peer leaves, the core closes it, or the framing breaks.
pub async fn serve<S>(shared: Shared, profile: Arc<HostProfile>, stream: S, peer: PeerInfo)
where
    S: AsyncRead + AsyncWrite + Unpin + 'static,
{
    serve_counted(shared, profile, stream, peer, None).await;
}

/// `serve` for a connection that holds a pre-authentication slot, which it gives back once it is authorised.
pub async fn serve_counted<S>(shared: Shared, profile: Arc<HostProfile>, stream: S, peer: PeerInfo, pre_auth: Option<PreAuthPermit>)
where
    S: AsyncRead + AsyncWrite + Unpin + 'static,
{
    serve_linked(shared, profile, stream, peer, pre_auth, None, Vec::new()).await;
}

/// `serve_counted` for a connection over a transport that measures its path, so the picture's bitrate follows it.
pub async fn serve_linked<S>(
    shared: Shared,
    profile: Arc<HostProfile>,
    stream: S,
    peer: PeerInfo,
    pre_auth: Option<PreAuthPermit>,
    link: Option<Arc<dyn LinkControl>>,
    after_authorisation: Vec<Frame>,
) where
    S: AsyncRead + AsyncWrite + Unpin + 'static,
{
    let (mut reader, writer) = tokio::io::split(stream);
    let (outbound, frames) = outbound();
    spawn_local(write_frames(writer, frames));

    let session_id = shared.lock().allocate_session();
    let deps = HostDeps {
        random: Box::new(SystemRandomSource) as Box<dyn Random>,
        pins: shared.lock().pins.clone(),
        clock: profile.clock.clone(),
        admission: Box::new(SingleDeviceAdmission { shared: shared.clone(), clock: profile.clock.clone() }),
    };
    let config = HostConfig {
        build: profile.build.clone(),
        host_id: profile.host_id.clone(),
        host_name: profile.host_name.clone(),
        identity_public_key: profile.identity_public_key.clone(),
        mac_addresses: profile.mac_addresses.clone(),
        peer_public_key: peer.public_key.clone(),
        arrived_through_relay: peer.via_relay,
    };
    let now = profile.clock.now_seconds();
    let governor_floor = RateGovernor::floor_for_peer(peer.address);
    let mut connection = Connection {
        shared,
        profile,
        peer,
        outbound,
        session: HostSession::new(config, deps),
        session_id,
        liveness: LivenessTracker::started_at(now),
        video_for_session: None,
        registered: false,
        clipboard_chunks: super::clipboard::new_reassembler(),
        clipboard_frame_id: 0,
        pre_auth,
        previews: PreviewTransfers::default(),
        governor: link.as_ref().map(|_| RateGovernor::with_floor(GOVERNOR_STARTING_KBPS, governor_floor)),
        parity: ParityGovernor::default(),
        link,
        after_authorisation,
    };
    connection.run(&mut reader).await;
    connection.finish();
}

async fn write_frames<W: AsyncWrite + Unpin>(mut writer: W, mut frames: OutboundReceiver<Frame>) {
    while let Some(frame) = frames.recv().await {
        // A peer that has stopped reading blocks the write; the queue passing its high-water mark is what ends it.
        let bytes = frame.encode();
        let written = tokio::select! {
            written = writer.write_all(&bytes) => written.is_ok(),
            () = frames.overflowed() => false,
        };
        if !written {
            break;
        }
    }
    let _shutdown = writer.shutdown().await;
}

impl Connection {
    async fn run<R: AsyncRead + Unpin>(&mut self, reader: &mut R) {
        let mut decoder = FrameDecoder::with_limit(UNPROVEN_PEER_FRAME_LIMIT);
        let mut chunk = vec![0u8; READ_CHUNK_BYTES];
        let mut ticks = interval(TICK);
        let mut governor_ticks = interval(GOVERNOR_TICK);
        let mut approvals = self.shared.approvals.subscribe();
        let mut approvals_open = true;
        loop {
            let flow = tokio::select! {
                read = reader.read(&mut chunk) => match read {
                    Ok(0) | Err(_) => Flow::Closed,
                    Ok(count) => self.on_bytes(&mut decoder, &chunk[..count]),
                },
                () = self.outbound.overflowed() => Flow::Closed,
                _ = ticks.tick() => self.on_tick(),
                _ = governor_ticks.tick(), if self.governor.is_some() => {
                    self.govern_rate();
                    Flow::Open
                },
                decision = approvals.recv(), if approvals_open => match decision {
                    Ok(decision) => self.on_approval(decision),
                    Err(broadcast::error::RecvError::Lagged(_)) => Flow::Open,
                    Err(broadcast::error::RecvError::Closed) => {
                        approvals_open = false;
                        Flow::Open
                    }
                },
            };
            if flow == Flow::Closed {
                return;
            }
        }
    }

    /// Feeds bytes to the framer and handles each whole frame. A framing error means the byte stream is out of step, and
    /// nothing after it can be trusted.
    fn on_bytes(&mut self, decoder: &mut FrameDecoder, bytes: &[u8]) -> Flow {
        decoder.push(bytes);
        loop {
            match decoder.next_known_frame() {
                Ok(Some(frame)) => {
                    if self.on_frame(frame) == Flow::Closed {
                        return Flow::Closed;
                    }
                    // Hellos and pairing steps are small; once the session is authorised, files and clipboards are not.
                    if self.registered {
                        decoder.set_limit(MAX_FRAME_LENGTH);
                    }
                }
                Ok(None) => return Flow::Open,
                Err(_) => return Flow::Closed,
            }
        }
    }

    /// Sets the picture's bitrate and repair data from what the link is measured to carry. Before the session is authorised there
    /// is no picture to set, and a link not yet measured gives no reading.
    fn govern_rate(&mut self) {
        let (Some(link), Some(governor)) = (self.link.as_ref(), self.governor.as_mut()) else { return };
        if !self.registered {
            return;
        }
        let Some(reading) = link.reading() else { return };
        if let Some(group) = self.parity.group_for(&reading) {
            link.set_parity_group(group);
        }
        // The first decision is always applied, so a new session starts at the governor's figure and not at the encoder's own.
        governor.set_floor_for_peer(reading.peer);
        let uncapped = self.shared.lock().sessions.get(&self.session_id).is_some_and(|slot| slot.link_cap_kbps.is_none());
        let decided = governor.decide(&Reading { ceiling_kbps: GOVERNOR_CEILING_KBPS, link: reading });
        if decided.is_some() || uncapped {
            let target = governor.target_kbps();
            self.shared.lock().set_link_cap(self.session_id, Some(target));
        }
    }

    /// The Mac user's answer reaches every connection; only the session that asked acts on it.
    fn on_approval(&mut self, decision: ApprovalDecision) -> Flow {
        if decision.session != self.session_id {
            return Flow::Open;
        }
        let actions = self.session.resolve_approval(decision.approved);
        self.apply_all(actions)
    }

    fn on_frame(&mut self, frame: Frame) -> Flow {
        if self.evicted() {
            return Flow::Closed;
        }
        if counts_as_life(self.session.state().phase(), frame.kind) {
            self.liveness.heard(self.now());
        }
        if self.registered && self.video_for_session.is_none() {
            let now = self.now();
            let mut state = self.shared.lock();
            state.hold.heard(self.session_id, now);
            if let Some(slot) = state.sessions.get_mut(&self.session_id) {
                slot.last_heard = now;
            }
        }
        if self.video_for_session.is_some() {
            // A video connection only carries frames out; key and transport requests are answered on the control connection.
            return Flow::Open;
        }
        let actions = self.session.on_frame(frame);
        self.apply_all(actions)
    }
}
