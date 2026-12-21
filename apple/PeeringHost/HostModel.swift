import AppKit
import ApplicationServices
import Foundation
import IOKit.pwr_mgt
import Observation
import PeeringKit
import RemoteCore
import WidgetKit
import os

/// Host diagnostics, visible with:
/// `log stream --predicate 'subsystem == "pl.dmq.peering.host"'`

/// The single place HostEvent values cross from the network queue to the main actor.
@MainActor
@Observable
final class HostModel {
    enum Status: Equatable {
        case idle
        case starting
        case listening(port: UInt16)
        case failed(LocalizedStringResource)

        var isListening: Bool {
            if case .listening = self { return true }
            return false
        }
    }

    var status: Status = .idle {
        didSet { publishHostWidgetState() }
    }
    var deviceName = "" {
        didSet { publishHostWidgetState() }
    }
    var deviceID = ""

    var pairing: PairingPrompt?
    /// How the last pairing ended, a moment rather than a state: set only through ``showPairingOutcome(_:)``, which takes it down again.
    private(set) var lastOutcome: PairingOutcome?
    private var pairingOutcomeTask: Task<Void, Never>?
    /// Long enough to read the device's name; it was once never cleared, and "Device paired" stayed in the window for good.
    static let pairingOutcomeShownFor: Duration = .seconds(8)

    /// The last send to the phone, for the menu bar to say; set through ``showFileSendOutcome(_:)``, which takes it down again.
    private(set) var fileSendOutcome: FileSendOutcome?
    private var fileSendOutcomeTask: Task<Void, Never>?
    static let fileSendOutcomeShownFor: Duration = .seconds(6)

    func showFileSendOutcome(_ outcome: FileSendOutcome) {
        fileSendOutcome = outcome
        fileSendOutcomeTask?.cancel()
        fileSendOutcomeTask = Task { [weak self] in
            try? await Task.sleep(for: Self.fileSendOutcomeShownFor)
            guard !Task.isCancelled else { return }
            self?.fileSendOutcome = nil
        }
    }

    /// A newer outcome replaces the one showing and restarts the time.
    func showPairingOutcome(_ outcome: PairingOutcome) {
        lastOutcome = outcome
        pairingOutcomeTask?.cancel()
        pairingOutcomeTask = Task { [weak self] in
            try? await Task.sleep(for: Self.pairingOutcomeShownFor)
            guard !Task.isCancelled else { return }
            self?.lastOutcome = nil
        }
    }

    var connectedClients: [ConnectedClient] = [] {
        didSet {
            publishHostWidgetState()
            sourceResolver?.setHasAudience(!connectedClients.isEmpty)
            if connectedClients.isEmpty, !oldValue.isEmpty { releaseSessionMemory() }
            updateLargerText()
        }
    }
    var pairedClientIDs: [String] = []

    /// Held only so the client count can tell it whether anyone is watching.
    @ObservationIgnored var sourceResolver: ScreenCaptureSourceResolver?

    // Held while at least one client is connected, released when the last one disconnects: the
    // display stays lit so ScreenCaptureKit does not turn a healthy stream into black frames.
    var sleepAssertionID: IOPMAssertionID = 0

    var agentSleepAssertionID: IOPMAssertionID = 0

    // The assertion that keeps the Mac up on its own, with no permission prompt. It is not the
    // lid-close switch, whatever the name says: `PreventSystemSleep` is what `caffeinate -s` takes,
    // and macOS reads a closed lid on a different path. See ``setKeepRunningWithLidClosed(_:)``.
    var lidSleepAssertionID: IOPMAssertionID = 0
    var preferenceDisplaySleepAssertionID: IOPMAssertionID = 0
    var preventLidCloseSleep: Bool = UserDefaults.standard.bool(forKey: "preventLidCloseSleep")

    /// The intention, not the reading: SleepDisabled in pmset -g can disagree after a crash (see adoptLidCloseSleepSetting()).
    var keepRunningWithLidClosed =
        UserDefaults.standard.bool(forKey: HostModel.keepRunningWithLidClosedKey)

    /// nil when unasked or when sudo will not list, which the row treats as not knowing rather than not installed.
    var lidCloseRuleInstalled: Bool?

    var lidCloseBusy = false

    var lidCloseFailure: String?

    /// Kept apart from keepRunningWithLidClosed (what was asked): they diverge after a crash, force quit or an outside pmset.
    var lidCloseSystemState: LidCloseSleep.SleepDisabledState?

    /// The switches above do not know whether anybody is using the Mac, so left on they hold a laptop awake indefinitely; this adds the when.
    var keepAwakeScheduleEnabled =
        UserDefaults.standard.bool(forKey: HostModel.keepAwakeScheduleEnabledKey)

    var keepAwakeStartHour =
        UserDefaults.standard.object(forKey: HostModel.keepAwakeScheduleStartHourKey) as? Int
            ?? HostModel.keepAwakeDefaultStartHour

    /// Exclusive, 0-23. Lower than the start means the window crosses midnight.
    var keepAwakeEndHour =
        UserDefaults.standard.object(forKey: HostModel.keepAwakeScheduleEndHourKey) as? Int
            ?? HostModel.keepAwakeDefaultEndHour

    /// Kept so the pane can tell a deliberate release from a pmset setting removed by hand, which is the state the recovery path exists for.
    var keepAwakeWithheld = false

    var keepAwakeScheduleTask: Task<Void, Never>?

    /// Kept apart from the switches because a release would be undone within a minute: the schedule re-applies on a clock.
    var keepAwakeRelease = KeepAwakeRelease.notReleased

    /// pmset writes the wake into the machine schedule, which fires with nothing running; wake-on-LAN cannot help a phone arriving over the relay.
    var wakeScheduleHour: Int? =
        UserDefaults.standard.object(forKey: HostModel.wakeScheduleHourKey) as? Int

    var wakeScheduleBusy = false
    var wakeScheduleFailure: String?

    /// Read first because pmset allows one repeating pair and setting ours replaces whatever was there.
    var otherScheduledEvents: [String] = []

    var idleSleepMinutes: Int?

    var keepAwakePromptTask: Task<Void, Never>?

    var powerSource = PowerSourceMonitor.read()
    var powerSourceMonitor: PowerSourceMonitor?

    /// Off unless the user turns it on: a laptop kept awake on its battery in a bag runs down and gets hot.
    var keepAwakeOnBattery = UserDefaults.standard.bool(forKey: HostModel.keepAwakeOnBatteryKey)

    /// Set rather than shown directly so the pane can raise it; a model must not put up a dialog from nowhere.
    var asksToReleaseKeepAwake = false

    /// The lid-close check is here, not in start(), because the Mac it matters on has its window closed after a crash.
    init() {
        Task { await adoptLidCloseSleepSetting() }
        startResourceSampling()
        // Started here so a Mac restarted inside its own window does not sit with the schedule off until the pane opens.
        updateKeepAwakeScheduleWatch()
        watchPowerSource()
    }

    var log: [HostLogEntry] = []

    let permissions = Permissions()

    /// Own lock and @unchecked Sendable: commands arrive on the network queue and teardown on the main actor, and hopping either would put pointer events behind SwiftUI.
    let input = InputInjector()

    let displayPrivacy = DisplayPrivacyController()

    let privacyCurtain = DisplayPrivacyCurtain()

    var displayObserver: NSObjectProtocol?
    var privacyModeEnabled = false

    /// What is actually streamed, as the coordinator reports it; a client's ask is not this until it succeeds.
    var capturingSource: CaptureSource? {
        didSet { if capturingSource != oldValue { updateLargerText() } }
    }

    @ObservationIgnored let largerText = LargerTextWhileStreaming()
    /// The display chosen to scale for a window or app stream, kept for as long as that source streams: scaling moves the window, and asking again which display holds it can answer with a neighbour.
    @ObservationIgnored var scaledDisplayChoice: (source: CaptureSource, display: CGDirectDisplayID)?

    /// The phone whose resolution, frame rate and larger-text choices are in force. See ``HostSettings``.
    @ObservationIgnored var streamPreferenceOwner: Data?

    /// The last source that was counted, so a phone replaying its source on every reconnect is not counted as a change each time.
    @ObservationIgnored var lastCountedCaptureSource: CaptureSource?

    var catalog: CaptureCatalog?

    /// On the model because a menu bar app runs with its window closed. Sampled from launch since a rate needs two readings.
    var resources = HostResourceSampler()

    /// Where a relayed client's picture goes besides the relay; nil while on it. Written only by ``noteDirectPath()``.
    var directPathKind: PathKind?

    /// A pin carries no name and the name goes when the connection ends, so it is persisted for devices not attached.
    var clientNames: [String: String] =
        UserDefaults.standard.dictionary(forKey: HostModel.clientNamesKey) as? [String: String] ?? [:]

    static let clientNamesKey = "Peering.clientNames"

    /// Nil until the first client opens a video connection: building one touches the catalogue, which needs Screen Recording. Written only from start() and stop().
    var coordinator: VideoCoordinator?

    var screenWatchTask: Task<Void, Never>?
    @ObservationIgnored let textFocusWatcher = TextFocusWatcher()
    @ObservationIgnored let frontmostAppWatcher = FrontmostAppWatcher()
    @ObservationIgnored let pointerWatcher = PointerWatcher()

    /// Held so a problem is not announced twice: a denied grant fails on every stream attempt.
    var announcedCaptureProblem: String?

    var server: HostServer?
    var relayRegistration: RelayHostRegistration?

    /// Only half the answer: whether the relay then reached APNs is not visible from this Mac.
    var pushTestResult: LocalizedStringResource?

    var nativeTerminalWatcher: NativeTerminalWatcher?
    let terminalHooks = TerminalHookController()
    var pins: PinStore?
    var identity: SelfSignedIdentity?
    var spaceObserver: NSObjectProtocol?
    var captureEnvironmentObservers: [(center: NotificationCenter, observer: NSObjectProtocol)] = []

    /// Bounded: an unbounded array in @Observable state re-renders forever.
    static let maxEvents = 60

    var port: UInt16 = HostModel.storedPort()

    // MARK: - Capture

    var captureResolution: CaptureResolution = HostModel.storedCaptureResolution()
    var captureFrameRate: CaptureFrameRate = HostModel.storedCaptureFrameRate()
    var captureCodec: VideoCodec = HostModel.storedCaptureCodec()

    // MARK: - Virtual display

    /// Displays made at the phone's request; session-scoped, they go when the client that asked goes. See HostModel+VirtualDisplayManagement.swift.
    var managedVirtualDisplays: [VirtualDisplay] = []

    /// The management path derives a distinct product from this too: the window server accepted serial-only identities but reset their modes to 800 by 600. Never reuses a serial, to avoid racing the window server teardown.
    var nextManagedVirtualDisplaySerial: UInt32 = 1

    /// `VirtualDisplay.init` turns the main run loop, so Stop or Quit can run mid-call; the creator
    /// compares this before retaining what it made.
    var virtualDisplayCreationGeneration: UInt64 = 0

    /// A depth, not a flag: display waits turn the run loop, so one teardown can begin inside another.
    var virtualDisplayTeardownDepth = 0
    var isTearingDownVirtualDisplays: Bool { virtualDisplayTeardownDepth > 0 }

    /// The wait inside VirtualDisplay turns the main run loop, so a second add/remove can arrive mid-operation; it is dropped so limit checks and fallback choices stay valid.
    var isMakingVirtualDisplay = false

    /// Bounded: a long-running host should not keep a year of history in UserDefaults.
    var sessions: [HostSessionRecord] =
        UserDefaults.standard.data(forKey: HostModel.sessionsKey)
            .flatMap { try? JSONDecoder().decode([HostSessionRecord].self, from: $0) }
            .map { Array($0.prefix(HostModel.maxSessions)) } ?? []

    var openSessions: [String: OpenSession] =
        UserDefaults.standard.data(forKey: HostModel.openSessionsKey)
            .flatMap { try? JSONDecoder().decode([String: OpenSession].self, from: $0) } ?? [:]

    /// Whether the store has been checked for what the last process abandoned. Once per process:
    /// after that, anything in ``openSessions`` is one of ours, running.
    var hasAdoptedAbandonedSessions = false

    // MARK: - Sleep prevention

    var batteryWatchdog: Task<Void, Never>?

}
