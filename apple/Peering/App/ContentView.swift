import PeeringKit
import RemoteCore
import StoreKit
import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(SessionModel.self) var model
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.requestReview) private var requestReview

    @AppStorage(PreferenceKeys.hasSeenWelcome) private var hasSeenWelcome = false
    @AppStorage(PreferenceKeys.hasDismissedFirstConnection) private var hasDismissedFirstConnection = false

    /// The first-connection guide owns the screen until the first Mac is paired, including the handshake and the code (a pairing in progress holds it even once the pin is written, so the picker never flashes between the guide and the session).
    var coversPairing: Bool {
        guard hasSeenWelcome, !hasDismissedFirstConnection else { return false }
        switch model.phase {
        case .confirming: return true
        default: return model.pins.isEmpty
        }
    }

    private var isRemoteScreen: Bool {
        // A drop leaves the phase at `.failed`; a session being resumed keeps this screen (unmounting it loses the zoom, open panel and dock), one the user stepped away from does not.
        guard model.isSessionOnScreen else { return false }
        if model.isBeingPutBack {
            if let session = model.activeSession, session.isComingBack, !session.hasBeenReady {
                return model.phase == .ready
            }
            return true
        }
        switch model.phase {
        case .ready, .confirming: return true
        default: return false
        }
    }

    /// Owned here, not by the picker: the picker is removed the moment the session is ready, which would destroy the card mid-read. Also holds the failure the picker's alert has already seen.
    @State var acknowledgedFailure: String?
    /// Read once per connection rather than on every render: it is a file on disk.
    @State var connectingPicture: WallpaperStore.Prepared?
    /// The card this connecting screen grows out of, taken once so no later connect can reuse it.
    @State var connectingOrigin: CGRect?
    @State var holdsLaunch = UserDefaults.standard.bool(forKey: SessionModel.resumeKey)
    @State private var isLaunchRestore = UserDefaults.standard.bool(forKey: SessionModel.resumeKey)
    /// Past this the cover gives way to the tabs even if the Mac has not answered, so a dead Mac cannot hold the app on a loading screen.
    private static let launchHoldCap: Duration = .seconds(12)
    @State var launchPicture = WallpaperStore.atLaunch
    @State var launchFailure: String?
    @State var launchConnected = false
    let launchStartedAt = MonotonicStamp()
    /// Whether the pairing now under way is the first Mac's, noted when the code is asked for because by the time it ends the pin is written and the guide no longer covers it.
    @State private var pairingIsFirst = false
    @State private var celebratesPairing = false
    @State private var waitsForFirstPicture = false
    @State var showsConnecting = false
    @State var connectingSince: MonotonicStamp?
    /// The renderer's frame count when this connection began: it counts for the app's lifetime, so "no picture yet" is measured from here.
    @State var framesAtConnect: Int?
    @State var connectingFailure: String?
    @State var connectingIsSlow = false
    @State var connectingDidSucceed = false
    @State var connectingIsFading = false
    @State var slowTask: Task<Void, Never>?
    @State var connectingDismissTask: Task<Void, Never>?

    /// A floor so an instant LAN handshake still reads as an arrival rather than a flicker.
    static let connectingShownFor: TimeInterval = 1.5

    /// Not a timeout and nothing is cancelled: past this the card stops saying Connecting and offers a way out.
    static let connectingSlowAfter: TimeInterval = 12

    /// Long enough for the sequence to tick its remaining steps and hold its finish; shorter cut it off mid-step.
    static let connectingSuccessShownFor: TimeInterval = ConnectingSequence.longestFinish

    /// Opacity only: scaling the screen away makes the desktop behind it lurch. A timing curve rather than a spring because ``scheduleConnectingFade(after:allowFailure:celebrating:)`` sleeps for exactly this long, and a sleep outliving its animation leaves an invisible view eating taps.
    static let connectingFadeDuration: TimeInterval = 0.34
    static let connectingFade = Animation.timingCurve(
        0.4, 0, 0.2, 1,
        duration: connectingFadeDuration
    )

    var body: some View {
        // A ZStack, not a Group: a Group is transparent, so a branch change has no container to interpolate and only cross-fades.
        ZStack {
            // A session outranks the introduction (load-bearing order): the widget URL and automatic resume connect without a tap, so a first launch that is also a resume would otherwise land on welcome with a live session behind it.
            // One branch for the guide and its last beat, so the same view carries on rather than being replaced by another: its steps stay where they are and tick to done.
            if coversPairing || celebratesPairing {
                FirstConnectionScreen(isConnected: celebratesPairing, waitsForPicture: waitsForFirstPicture) {
                    withAnimation(Motion.settle) { hasDismissedFirstConnection = true }
                }
                    .transition(.opacity)
            } else if !hasSeenWelcome, isRemoteScreen {
                Color.clear
            } else if !hasSeenWelcome {
                OnboardingFlow {
                    withAnimation(Motion.settle) {
                        // Finishing the tour, first time or replayed, is when the guide is owed: a "later" tapped on an earlier run must not swallow it.
                        hasDismissedFirstConnection = false
                        hasSeenWelcome = true
                    }
                    model.startBrowsing()
                }
                    .environment(model.storeManager)
                    .transition(.opacity)
            } else {
                // Kept mounted under a session: rebuilding the tab view and its glass on every close stuttered both ways.
                HostPickerView(acknowledgedFailure: $acknowledgedFailure)
                    .allowsHitTesting(!isRemoteScreen)
                    .accessibilityHidden(isRemoteScreen)
                    // Only the screen on top fades: what changed on the tabs under it (order of Macs, layout) is already there when it goes.
                    .transaction(value: isRemoteScreen) {
                        $0.animation = nil
                        $0.disablesAnimations = true
                    }
                    .transition(.opacity)
            }

            if isRemoteScreen, !(coversPairing || celebratesPairing || model.isAddingMac) {
                RemoteScreen()
                    .transition(.opacity)
            }

            // Over the screen, not in place of the tabs: the Screen page is pushed while the stack appears, and only an opaque cover hides that slide, as the connecting card does on a tap.
            if holdsLaunch, hasSeenWelcome, !(coversPairing || celebratesPairing) {
                launchCover
            }

            if showsConnecting {
                ConnectingView(
                    hostName: model.shownHostName,
                    failure: HostWireText.localized(connectingFailure),
                    isSlow: connectingIsSlow,
                    isConnected: connectingDidSucceed,
                    onDismiss: dismissConnecting,
                    onCancel: cancelConnecting,
                    stage: connectingStep,
                    lastPicture: connectingPicture
                )
                .modifier(GrowFromCard(origin: connectingOrigin) {
                    if let hostID = model.currentHostID {
                        MacCard(
                            hostID: hostID, name: model.macName(hostID: hostID),
                            detail: String(localized: "Connecting…"), status: .online,
                            footerHeight: MacCard.shortcutsHeight)
                    }
                })
                .opacity(connectingIsFading ? 0 : 1)
                // Stops taking taps as soon as it starts leaving: opacity is a paint, not a permission. While up it keeps hit testing so a tap during a handshake cannot start a second connection.
                .allowsHitTesting(!connectingIsFading)
                .transition(.opacity)
            }
        }
        // Keyed to the connecting phases, not `model.isBusy`: isBusy is also true for `.ready`, which left the card up over a session that had succeeded.
        // The Mac being dialled can be named a moment after the phase changes; the picture follows it.
        .onChange(of: model.currentHostID) { _, hostID in
            guard showsConnecting, connectingPicture == nil else { return }
            loadConnectingPicture(hostID: hostID)
        }
        .onChange(of: showsConnecting || holdsLaunch, initial: true) { _, shown in model.connectingCover.isShown = shown }
        .onChange(of: isConnectingPhase, initial: true) { _, connecting in
            connecting ? beginConnecting() : endConnecting()
        }
        .task {
            guard holdsLaunch else { return }
            // A cap, not the normal end: the cover leaves when the session is ready, or when a failure on it is dismissed.
            try? await Task.sleep(for: Self.launchHoldCap)
            guard launchFailure == nil else { return }
            withAnimation(Motion.settle) { holdsLaunch = false }
        }
        .onChange(of: model.phase) { old, new in
            if case .confirming = new { pairingIsFirst = coversPairing }
            if case .confirming = old, new == .ready, pairingIsFirst {
                pairingIsFirst = false
                celebratePairing()
            }
            // A Mac already paired connects without a code, which would leave the guide up over its session.
            if new == .ready, model.isAddingMac { model.isAddingMac = false }
        }
        .onChange(of: model.phase) { _, phase in
            guard isLaunchRestore else { return }
            switch phase {
            case .ready:
                isLaunchRestore = false
                Task { await finishLaunchCover() }
            case .failed(let message):
                // Told on the cover the person is already looking at, not on the tabs behind it.
                launchFailure = message
                isLaunchRestore = false
            default:
                break
            }
        }
        // A failure that lands while the card is up belongs on the card; the picker's alert is for a screen the user can no longer see.
        .onChange(of: model.phase) { _, phase in
            // The sheet says it itself, so the picker behind it must not raise it again.
            if case .failed(let message) = phase, model.isAddingMac { acknowledgedFailure = message }
            guard case .failed(let message) = phase, showsConnecting else { return }
            connectingDismissTask?.cancel()
            connectingDismissTask = nil
            withAnimation(reduceMotion ? .easeOut(duration: 0.16) : Motion.settle) {
                connectingIsFading = false
                connectingDidSucceed = false
                connectingFailure = message
            }
        }
        // Keyed to a session arriving, not `phase`, which changes several times on the way in.
        .animation(Motion.settle, value: isRemoteScreen)
        .animation(Motion.settle, value: hasSeenWelcome)
        .onChange(of: isRemoteScreen, initial: true) { _, remote in
            let isPad = UIDevice.current.userInterfaceIdiom == .pad
            OrientationLock.shared.allowed = isPad
                ? .all
                : (remote ? .allButUpsideDown : .portrait)

            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene }).first
            else { return }

            // Writing the mask is not enough: UIKit keeps the value it last read (`.portrait`, from the landing screen) unless told to re-read, so landscape stayed excluded.
            scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()

            // Only the landing screen requests a rotation. On the remote screen, requesting a geometry names the current orientation and reads as stay put, which made rotation look disabled.
            if !remote, !isPad {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
            }
        }
        .sheet(isPresented: Binding(get: { model.isAddingMac }, set: { model.isAddingMac = $0 })) {
            AddMacSheet()
        }
        // A lock inside a sheet needs its own presenter (see ``SwiftUI/View/presentsPaywall(_:)``).
        .presentsPaywall(model)
        .presentsWhatsNew()
        .onChange(of: model.wantsReviewPrompt) { _, wants in
            guard wants else { return }
            model.wantsReviewPrompt = false
            requestReview()
        }

        .sheet(isPresented: Binding(
            get: { model.spentAllowance != nil },
            set: { if !$0 { model.dismissSpentAllowance() } }
        )) {
            AllowanceSpentView(
                plan: model.spentAllowance ?? .free,
                onDismiss: { model.dismissSpentAllowance() }
            )
            .environment(model.storeManager)
            .preferredColorScheme(.dark)
            .formSheetBackground()
        }
    }

    /// `.confirming` is excluded: a pairing code is on screen by then and the session's own screen is the place for it.
    /// Dialling counts too: a Tailscale dial races the relay, and its phase can go straight from idle to ready.
    private var isConnectingPhase: Bool {
        if model.isDialling, model.phase != .ready { return true }
        // Held past the handshake until the first picture: a ready session over a black screen read as not connected. Agents stream no picture.
        if model.phase == .ready, framesAtConnect != nil, !PictureArrival.hasArrived(framesNow: model.frameArrived, framesAtStart: framesAtConnect), model.activeSession?.mode != .workspace {
            return true
        }
        switch model.phase {
        case .connecting, .handshaking: return true
        default: return false
        }
    }

    private func celebratePairing() {
        hasDismissedFirstConnection = true
        withAnimation(Motion.settle) { celebratesPairing = true }
        let framesAtStart = model.frameArrived
        Task {
            try? await Task.sleep(for: .milliseconds(1700))
            // The Screen page under the guide shows a spinner until the first picture; the guide waits for it (and says so) rather than handing over to a spinner.
            withAnimation(Motion.settle) { waitsForFirstPicture = true }
            let giveUp = ContinuousClock.now + .seconds(4)
            while !PictureArrival.hasArrived(framesNow: model.frameArrived, framesAtStart: framesAtStart),
                  model.activeSession?.mode != .workspace, ContinuousClock.now < giveUp {
                try? await Task.sleep(for: .milliseconds(50))
            }
            withAnimation(Motion.settle) { celebratesPairing = false }
            waitsForFirstPicture = false
        }
    }
}

#Preview {
    ContentView()
        .environment(SessionModel())
}
