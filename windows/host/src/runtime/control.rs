//! How the window and the tray see the host: a snapshot the runtime publishes about once a second, and the commands
//! they send back. Both are plain data, so they cross from the runtime thread to the UI thread.

use std::sync::mpsc::{Receiver, Sender};
use std::sync::{Arc, Mutex};

use peering_core::file_send::SendItem;
use peering_core::paired_list::ResetOutcome;
use peering_core::pairing::ApprovalDecision;
use peering_core::ports::input::InputSink;
use peering_core::session::slots::sessions_of_client;
use peering_core::video::intent::VideoIntent;
use peering_wire::handshake::ErrorPayload;
use peering_wire::pairing_payload;

use super::lock::lock_ignoring_poison;
use super::problem_source::ProblemSource;
use super::shared::HostState;

const PUBLISH_INTERVAL_SECONDS: f64 = 1.0;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum RelayStatus {
    #[default]
    Off,
    Connecting,
    Registered,
    Retrying,
    /// The relay refuses this PC because its clock is off by more than the relay accepts.
    ClockSkew,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct OfferView {
    pub code: String,
    pub client_name: String,
    pub via_relay: bool,
    /// The QR content that carries the code and the secret for the phone to scan.
    pub code_link: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ApprovalView {
    pub id: u64,
    pub client_name: String,
    /// Whole seconds left to answer, as of the snapshot.
    pub seconds_left: u64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DeviceView {
    pub id: String,
    pub name: String,
    pub last_seen_unix: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct HostSnapshot {
    pub hosting: bool,
    pub relay: RelayStatus,
    pub connected_clients: usize,
    /// The QR content that identifies this host's device id.
    pub host_link: String,
    pub offer: Option<OfferView>,
    pub approvals: Vec<ApprovalView>,
    pub devices: Vec<DeviceView>,
    /// The frame rate the encoder runs at, as the window's choice shows it.
    pub frame_rate: u32,
    /// Whether the PC is reachable through the relay, as the person set it.
    pub relay_enabled: bool,
    /// The port the host listens on, which the firewall rule must name.
    pub port: u16,
    /// Whether Claude Code hooks are on, as the person set it.
    pub terminal_hooks: bool,
    /// Whether the host looks for newer builds, as the person set it.
    pub check_for_updates: bool,
    /// A newer build than this one, when the check found one.
    pub update: Option<peering_core::update::UpdateNotice>,
    /// Why the runtime ended, once it has. The tray shows it instead of a healthy-looking status.
    pub stopped: Option<String>,
    /// What is wrong while the host keeps running (capture recovering, a paired list that could not be read, a clock
    /// that is off). Each is a sentence for the window.
    pub problems: Vec<String>,
    /// The stored list of paired phones could not be read, so the window offers to start a new one.
    pub paired_list_unreadable: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum RuntimeCommand {
    SetHosting(bool),
    Approve(u64),
    Decline(u64),
    Forget(String),
    SetFrameRate(u32),
    SetRelayEnabled(bool),
    SetTerminalHooks(bool),
    SetCheckForUpdates(bool),
    /// What the Run entry says now, kept in the saved settings so they match.
    NoteStartAtLogin(bool),
    /// Move the unreadable paired list aside and start an empty one.
    ResetPairedDevices,
    /// Offer these files and folders to the phone using this PC, which fetches them once the person accepts.
    SendFiles(Vec<std::path::PathBuf>),
}

/// The UI's end of the channel. Clone it freely; it can be used from any thread.
#[derive(Clone)]
pub struct HostHandle {
    published: Arc<Mutex<HostSnapshot>>,
    commands: Sender<RuntimeCommand>,
    wake: Arc<tokio::sync::Notify>,
}

impl HostHandle {
    pub(super) fn new(published: Arc<Mutex<HostSnapshot>>, commands: Sender<RuntimeCommand>, wake: Arc<tokio::sync::Notify>) -> Self {
        Self { published, commands, wake }
    }

    pub fn snapshot(&self) -> HostSnapshot {
        lock_ignoring_poison(&self.published).clone()
    }

    /// Records that the runtime ended, so the window says why instead of showing its last healthy snapshot.
    pub fn report_stopped(&self, reason: String) {
        let mut published = lock_ignoring_poison(&self.published);
        published.hosting = false;
        published.connected_clients = 0;
        published.stopped = Some(reason);
    }

    /// False once the runtime has stopped and no longer reads commands.
    pub fn send(&self, command: RuntimeCommand) -> bool {
        let sent = self.commands.send(command).is_ok();
        self.wake.notify_one();
        sent
    }
}

/// The runtime's end: commands in, the published snapshot out.
pub(super) struct ControlChannel {
    pub(super) published: Arc<Mutex<HostSnapshot>>,
    pub(super) commands: Receiver<RuntimeCommand>,
    pub(super) last_publish: Option<f64>,
}

impl HostState {
    /// The snapshot as the UI shows it. `host_id` is this host's device id.
    pub fn snapshot(&self, host_id: &str, now: f64) -> HostSnapshot {
        HostSnapshot {
            hosting: self.hosting,
            relay: self.relay,
            connected_clients: self.sessions.len(),
            host_link: pairing_payload::host_link(host_id),
            offer: self.pairing.offer().map(|offer| OfferView {
                code: offer.code.clone(),
                client_name: offer.client_name.clone(),
                via_relay: offer.via_relay,
                code_link: offer.code_link.clone(),
            }),
            approvals: self
                .pairing
                .pending_approvals()
                .iter()
                .map(|pending| ApprovalView { id: pending.id, client_name: pending.client_name.clone(), seconds_left: pending.seconds_left(now) })
                .collect(),
            devices: self
                .pairing
                .paired_devices()
                .into_iter()
                .map(|device| DeviceView { id: device.id, name: device.name, last_seen_unix: device.last_seen_unix })
                .collect(),
            frame_rate: self.video.frame_rate(),
            relay_enabled: self.settings.relay_enabled,
            port: self.settings.port,
            terminal_hooks: self.settings.terminal_hooks,
            check_for_updates: self.settings.check_for_updates,
            update: self.update.clone(),
            stopped: self.stopped.clone(),
            problems: self.problems.values().cloned().collect(),
            paired_list_unreadable: self.problems.contains_key(&ProblemSource::PairedDevices),
        }
    }

    /// Ends every session of a client that was removed: a pin revoked under a live session would otherwise leave the
    /// phone its picture and its input. Each connection notices its slot is gone and closes.
    fn end_client_sessions(&mut self, client_id: &str) {
        let siblings = self.sessions.iter().map(|(id, slot)| (*id, slot.client_id.as_str()));
        for id in sessions_of_client(siblings, client_id) {
            self.sessions.remove(&id);
            self.pictures.forget_session(id);
        }
        self.video.request(VideoIntent::Detach(client_id.to_owned()));
        self.video.request(VideoIntent::StopWhenIdle);
        self.refresh_bitrate_ceiling();
        self.input.release_all();
        if !self.terminals.disconnect(client_id) {
            super::diagnostics::last_seen_unsaved();
        }
        self.refresh_keep_awake();
    }

    /// Starts a new paired list after the old one could not be read. The problem stays, with the reason, when it did not work.
    fn reset_paired_list(&mut self) {
        match self.paired_list.reset_unreadable() {
            ResetOutcome::Done | ResetOutcome::NothingStored => self.clear_problem(ProblemSource::PairedDevices),
            failed => self.set_problem(ProblemSource::PairedDevices, crate::strings::paired_list_reset_failed(failed)),
        }
    }

    /// Stops the sessions when hosting is switched off. Each is told first, so the client does not reconnect; the frame
    /// is queued ahead of the close, and the writer sends what is queued before it shuts the stream.
    fn stop_sessions(&mut self) {
        for (_, slot) in self.sessions.drain() {
            let _queued = slot.outbound.send(ErrorPayload::host_stopped_frame());
            self.video.request(VideoIntent::Detach(slot.client_id));
        }
        self.video.request(VideoIntent::StopWhenIdle);
        self.refresh_bitrate_ceiling();
        self.input.release_all();
        self.refresh_keep_awake();
    }
}

/// Takes the commands sent since the last pass. Taken on their own, so the control lock is never held with the state lock.
pub(super) fn take_commands(control: &mut ControlChannel) -> Vec<RuntimeCommand> {
    std::iter::from_fn(|| control.commands.try_recv().ok()).collect()
}

impl HostState {
    /// `sends` is what the disk said about each `SendFiles` command, in order, read before the state lock was taken.
    /// Applies taken commands. Approvals are returned, to be delivered to the waiting sessions after the lock is released.
    pub(super) fn apply_commands(&mut self, commands: Vec<RuntimeCommand>, sends: Vec<Vec<SendItem>>) -> Vec<ApprovalDecision> {
        let mut decisions = Vec::new();
        let mut sends = sends.into_iter();
        for command in commands {
            match command {
                RuntimeCommand::SetHosting(hosting) => {
                    self.hosting = hosting;
                    if !hosting {
                        self.stop_sessions();
                    }
                }
                RuntimeCommand::Approve(id) => decisions.extend(self.pairing.approve(id)),
                RuntimeCommand::Decline(id) => decisions.extend(self.pairing.decline(id)),
                RuntimeCommand::Forget(client_id) => {
                    self.pairing.revoke(&client_id);
                    self.end_client_sessions(&client_id);
                }
                RuntimeCommand::SetFrameRate(fps) => {
                    self.video.request(VideoIntent::SetFrameRate(fps));
                    self.set_settings(|settings| settings.frame_rate = fps);
                }
                RuntimeCommand::SetRelayEnabled(enabled) => self.set_settings(|settings| settings.relay_enabled = enabled),
                RuntimeCommand::SetTerminalHooks(enabled) => self.set_settings(|settings| settings.terminal_hooks = enabled),
                RuntimeCommand::SetCheckForUpdates(enabled) => self.set_settings(|settings| settings.check_for_updates = enabled),
                RuntimeCommand::NoteStartAtLogin(enabled) => {
                    if self.settings.start_at_login != enabled {
                        self.set_settings(|settings| settings.start_at_login = enabled);
                    }
                }
                RuntimeCommand::ResetPairedDevices => self.reset_paired_list(),
                RuntimeCommand::SendFiles(_) => {
                    let items = sends.next().unwrap_or_default();
                    let (outcome, unqueued) = self.send_files(&items);
                    super::diagnostics::log(&super::file_send::describe(&outcome, unqueued));
                }
            }
        }
        decisions
    }
}

impl ControlChannel {
    /// The slot to publish the snapshot into when the last one is older than the publish interval, else `None`. The caller
    /// builds the snapshot under the state lock and writes it here afterwards, so this lock is never held with that one.
    pub(super) fn publish_due(&mut self, now: f64) -> Option<Arc<Mutex<HostSnapshot>>> {
        if self.last_publish.is_some_and(|published| now - published < PUBLISH_INTERVAL_SECONDS) {
            return None;
        }
        self.last_publish = Some(now);
        Some(self.published.clone())
    }
}

/// Writes a snapshot built under the state lock into the slot `publish_due` named.
pub(super) fn publish(slot: &Mutex<HostSnapshot>, snapshot: HostSnapshot) {
    *lock_ignoring_poison(slot) = snapshot;
}


#[cfg(test)]
mod tests {
    use std::sync::{Arc, Mutex};

    use peering_core::video::intent::VideoIntent;

    use super::super::test_support::{runtime, slot};
    use super::{ControlChannel, HostSnapshot};

    #[test]
    fn the_snapshot_is_due_on_the_first_pass_and_then_once_per_interval() {
        let (_commands, inbox) = std::sync::mpsc::channel();
        let mut control = ControlChannel { published: Arc::new(Mutex::new(HostSnapshot::default())), commands: inbox, last_publish: None };
        assert!(control.publish_due(10.0).is_some());
        assert!(control.publish_due(10.5).is_none());
        assert!(control.publish_due(11.0).is_some());
    }

    #[test]
    fn a_ceiling_set_by_a_session_that_left_is_lifted_when_it_is_removed() {
        let runtime = runtime();
        let mut state = runtime.shared.lock();
        state.sessions.insert(1, slot("gone"));
        state.video.request(VideoIntent::SetBitrateCeiling(Some(1_500)));
        state.end_client_sessions("gone");
        assert_eq!(state.video.bitrate_ceiling_kbps(), None);
    }

    #[test]
    fn a_ceiling_is_lifted_when_hosting_stops() {
        let runtime = runtime();
        let mut state = runtime.shared.lock();
        state.sessions.insert(1, slot("phone"));
        state.video.request(VideoIntent::SetBitrateCeiling(Some(1_500)));
        state.stop_sessions();
        assert_eq!(state.video.bitrate_ceiling_kbps(), None);
    }
}
