import AppKit
import ApplicationServices
import Foundation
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
    typealias Listening = HostListening<LocalizedStringResource>

    /// Whether this Mac is listening, and under which server. Changed only by ``send(_:about:)``; ``status`` is read from it.
    private(set) var listening = Listening()

    /// The one way the listening state changes: the machine decides, and HostModel+Listening.swift carries out what it asks for. `event` is what a server reported, for the effect that applies it.
    func send(_ input: Listening.Input, about event: HostEvent? = nil) {
        let shownBefore = status
        let effects = listening.handle(input)
        if status != shownBefore { publishHostWidgetState() }
        for effect in effects { perform(effect, about: event) }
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
    /// Whether the store of paired phones can be read, for the window to say. Changed only in HostModel+PairedDevices.swift.
    var pairedDevices = PairedDevicesWatch()

    /// Held only so the client count can tell it whether anyone is watching.
    @ObservationIgnored var sourceResolver: ScreenCaptureSourceResolver?

    /// Everything that keeps this Mac awake, and the only code that changes its sleep settings.
    let sleepPrevention = SleepPreventionController()

    /// The displays made at a phone's request.
    @ObservationIgnored let virtualDisplays = VirtualDisplayManager()

    init() {
        sleepPrevention.launch(host: self)
        virtualDisplays.attach(to: self)
        privacyMode.attach(to: self)
        startResourceSampling()
        watchPairedDevicesStore()
    }

    var log: [HostLogEntry] = []

    let permissions = Permissions()

    /// On its own queue, with the gate of the server now running: commands arrive on the network queues and teardown on the main actor, and pointer events must not wait behind SwiftUI.
    let input = InputInjector()

    /// The gate of the server now running, kept so a departing client can empty it. See ``releaseInputLeftHeld()``. Written only where the server is put up and taken down.
    @ObservationIgnored var offDesktopGate: OffDesktopInputGate?

    /// Privacy Mode, and the only code that dims or covers this Mac's displays.
    @ObservationIgnored let privacyMode = PrivacyModeController()

    /// What is on for the phones and still to be taken back, see HostModel+SessionEffects.swift.
    @ObservationIgnored var sessionEffects = SessionEffects(on: SessionEffects.owedFromAnEarlierRun)

    /// What is actually streamed, as the coordinator reports it; a client's ask is not this until it succeeds.
    var capturingSource: CaptureSource? {
        didSet { if capturingSource != oldValue { updateLargerText() } }
    }

    @ObservationIgnored let largerText = LargerTextWhileStreaming()

    /// The size and rate the stream is captured at, and the phone whose choices they are. See ``HostSettings``.
    @ObservationIgnored let streamSettings = StreamSettings()

    /// The last source that was counted, so a phone replaying its source on every reconnect is not counted as a change each time.
    @ObservationIgnored var lastCountedCaptureSource: CaptureSource?

    var catalog: CaptureCatalog?

    /// On the model because a menu bar app runs with its window closed. Sampled from launch since a rate needs two readings.
    var resources = HostResourceSampler()

    /// Where a relayed client's picture goes besides the relay; nil while on it. Written only by ``noteDirectPath()``.
    var directPathKind: PathKind?

    /// A pin carries no name and the name goes when the connection ends, so it is persisted for devices not attached.
    var clientNames: [String: String] = HostDefaults.standard.clientNames.value

    /// Nil until the first client opens a video connection: building one touches the catalogue, which needs Screen Recording. Written only where the server is put up and taken down, in HostModel+Listening.swift.
    var coordinator: VideoCoordinator?

    var screenWatchTask: Task<Void, Never>?
    @ObservationIgnored let textFocusWatcher = TextFocusWatcher()
    @ObservationIgnored let frontmostAppWatcher = FrontmostAppWatcher()
    @ObservationIgnored let pointerWatcher = PointerWatcher()

    /// Held so a problem is not announced twice: a denied grant fails on every stream attempt.
    var announcedCaptureProblem: String?

    var server: HostServer?
    var relayRegistration: RelayHostRegistration?


    var nativeTerminalWatcher: NativeTerminalWatcher?
    let terminalHooks = TerminalHookController()
    var pins: PinStore?
    var identity: SelfSignedIdentity?
    var spaceObserver: NSObjectProtocol?
    var captureEnvironmentObservers: [(center: NotificationCenter, observer: NSObjectProtocol)] = []

    /// Bounded: an unbounded array in @Observable state re-renders forever.
    static let maxEvents = 60

    var port: UInt16 = ProtocolInfo.defaultPort

    // MARK: - Capture

    var captureCodec: VideoCodec = HostModel.storedCaptureCodec()

    /// The connections open now and the last few that ended. Bounded: a long-running host should not keep a year of history in UserDefaults.
    let sessionHistory = HostSessionHistoryStore()
}
