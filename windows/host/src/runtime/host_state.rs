//! Building the state the connections share from the platform adapters.

use std::collections::{BTreeMap, HashMap};
use std::sync::Arc;

use peering_agent::availability::{AgentAvailability, BinaryLocator};
use peering_agent::browse::AgentBrowser;
use peering_agent::adapter::AGENTS;
use peering_agent::manager::ClientAgents;
use peering_agent::push::AgentPushPlanner;
use peering_agent::routines::RoutineScheduler;
use peering_core::catalogue::{CatalogueService, SessionCatalogue};
use peering_core::files::browse::FileBrowser;
use peering_core::notice::NoticeTracker;
use peering_core::pairing::PairingService;
use peering_core::settings::HostSettings;
use peering_core::pointer::PointerTracker;
use peering_core::ports::clipboard::Clipboard;
use peering_core::ports::encoder::Encoder;
use peering_core::ports::input::InputSink;
use peering_core::ports::system::SystemActions;
use peering_core::files::vfs::FileSystem;
use peering_core::session::deps::PinStore;
use peering_core::terminal::manager::TerminalSessionManager;
use peering_core::video::coordinator::VideoCoordinator;

use super::agent::StdLauncher;
use super::audio::AudioPipeline;
use super::focus_pump::FocusPipeline;
use super::agent_browse::DiskFolders;
use super::control::RelayStatus;
use super::file_writer::FileWriter;
use super::thumbnails::SourcePictures;
use super::notifications::WaitingNotifications;
use super::pins::SecretPins;
use super::problem_source::ProblemSource;
use super::services::{BoxedEncoder, BoxedInput, BoxedSystem, HostExtras, HostServices, RebuildVideo, SharedCapture, SharedFileSystem};
use super::shared::HostState;
use super::terminal;
use super::video_handle::VideoHandle;
use super::{HostProfile, RuntimeError};

/// The adapters, with the stores that could fail to open already opened.
struct Opened {
    host_id: String,
    host_name: String,
    now: f64,
    secret_pins: Arc<SecretPins>,
    terminals: TerminalSessionManager,
    capture: SharedCapture,
    encoder: Box<dyn Encoder + Send>,
    rebuild_video: RebuildVideo,
    input: Box<dyn InputSink + Send>,
    system: Box<dyn SystemActions + Send>,
    files: Arc<dyn FileSystem + Send + Sync>,
    home_directory: String,
    agent_binaries: Box<dyn BinaryLocator>,
    clipboard: Arc<dyn Clipboard>,
    file_writer: FileWriter,
    extras: HostExtras,
}

impl HostState {
    /// Builds the state from the adapters. A paired list that could not be read starts empty and is shown as a problem.
    pub(super) fn new(profile: &HostProfile, services: HostServices) -> Result<Self, RuntimeError> {
        let HostServices { capture, encoder, input, system, secrets, files, terminal, rebuild_video, home_directory, agent_binaries, clipboard, file_disk, extras } = services;
        let file_writer = FileWriter::start(file_disk, Box::new(terminal::session_id_source())).map_err(RuntimeError::Executor)?;
        let terminals = terminal::manager(terminal, secrets.clone(), profile.clock.clone())?;
        let secret_pins = Arc::new(SecretPins::open(secrets)?);
        let pins_problem = secret_pins.load_problem();
        let opened = Opened {
            host_id: profile.host_id.clone(),
            host_name: profile.host_name.clone(),
            now: profile.clock.now_seconds(),
            secret_pins,
            terminals,
            capture: SharedCapture::new(capture),
            encoder,
            rebuild_video,
            input,
            system,
            files,
            home_directory,
            agent_binaries,
            clipboard,
            file_writer,
            extras,
        };
        let mut state = Self::assemble(opened);
        state.show_routine_problem();
        if let Some(problem) = pins_problem {
            state.set_problem(ProblemSource::PairedDevices, problem);
        }
        Ok(state)
    }

    fn assemble(opened: Opened) -> Self {
        let Opened { host_id, host_name, now, secret_pins, terminals, capture, encoder, rebuild_video, input, system, files, home_directory, agent_binaries, clipboard, file_writer, extras } = opened;
        let pins: Arc<dyn PinStore> = secret_pins.clone();
        Self {
            pairing: PairingService::new(&host_id, pins.clone()),
            pins,
            paired_list: secret_pins,
            catalogue: CatalogueService::new(),
            catalogues: SessionCatalogue::new(),
            video: VideoHandle::new(VideoCoordinator::new(capture.clone(), BoxedEncoder(encoder)), capture, rebuild_video),
            input: BoxedInput(input),
            hold: Default::default(),
            system: BoxedSystem(system),
            applications: extras.applications.clone(),
            wallpaper: extras.wallpaper.clone(),
            taskbar: extras.taskbar.clone(),
            foreground: extras.foreground.clone(),
            frontmost: Default::default(),
            agent_browser: Arc::new(AgentBrowser::new(DiskFolders(files.clone()), home_directory.clone())),
            files: Arc::new(FileBrowser::new(SharedFileSystem(files), home_directory)),
            archive_directory: extras.archive_directory.clone(),
            update: None,
            update_source: extras.releases.clone(),
            running_version: extras.version,
            agents: ClientAgents::new(StdLauncher::default).with_codex_home(super::agent::codex_home()),
            agent_availability: agent_availability(agent_binaries, now),
            agent_pushes: AgentPushPlanner::default(),
            routines: RoutineScheduler::new(extras.routines.storage, extras.routines.environment, extras.routines.zone),
            terminals,
            notifications: WaitingNotifications::default(),
            sessions: HashMap::new(),
            next_session: 0,
            catalog_checked_at: None,
            pictures: SourcePictures::new(extras.thumbnails.clone()),
            notices: NoticeTracker::default(),
            notice_checked_at: None,
            refusal: None,
            clipboard,
            file_writer,
            keeping_awake: false,
            pointer: PointerTracker::default(),
            audio: AudioPipeline::new(extras.audio),
            focus: FocusPipeline::new(extras.focus),
            privacy: super::privacy::PrivacyControl::new(extras.curtain),
            git_writes: super::agent_git::GitWrites::default(),
            settings: HostSettings::default_for(host_name),
            settings_saver: Arc::new(|_| Ok(())),
            hook_broker: None,
            hosting: true,
            relay: RelayStatus::Off,
            problems: BTreeMap::new(),
            stopped: None,
        }
    }
}

/// The first look for the agent CLI happens at startup, so the first hello does not wait for a search through `PATH`.
fn agent_availability(locator: Box<dyn BinaryLocator>, now: f64) -> AgentAvailability {
    let programs: Vec<&'static str> = AGENTS.iter().map(|(id, _)| *id).collect();
    let mut availability = AgentAvailability::new(locator, &programs);
    availability.check(now);
    availability
}
