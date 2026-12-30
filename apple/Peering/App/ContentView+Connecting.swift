import PeeringKit
import RemoteCore
import SwiftUI
import os

private let connectingLog = Logger(subsystem: "pl.dmq.peering", category: "connecting-screen")

extension ContentView {
    /// The cold-launch resume: the Mac that was open when the app was killed, told on the reconnecting screen at once instead of the tabs. A failure nothing is retrying takes the connecting screen's failure card, which says it and stays until read.
    var launchCover: some View {
        ZStack {
            if let launchFailure {
                ConnectingView(
                    hostName: launchHostName,
                    failure: HostWireText.localized(launchFailure),
                    isSlow: false,
                    isConnected: false,
                    onDismiss: {
                        acknowledgedFailure = launchFailure
                        withAnimation(Motion.settle) { holdsLaunch = false }
                        self.launchFailure = nil
                    },
                    onCancel: leaveLaunchCover,
                    stage: connectingStep,
                    lastPicture: launchPicture
                )
            } else {
                ReconnectingCard(
                    model: model,
                    stage: .redialling(attempt: model.reconnectAttempt, overRelay: model.activeSession?.connectionPath.map { $0 != .lan }),
                    origin: .reopened,
                    reached: launchConnected ? .recovered : ReconnectChecklist.Reached(redialPhase: model.phase),
                    hostName: launchHostName, disconnect: leaveLaunchCover, wallpaper: launchPicture
                )
            }
        }
        .environment(\.computerFrame, model.computerFrame(ofHost: model.currentHostID ?? LastMacStore().lastMac?.hostID))
        .animation(Motion.settle, value: launchFailure)
        .transition(.opacity)
    }

    private var launchHostName: String? { model.shownHostName ?? LastMacStore().lastMac?.name }

    var relaunchOutcome: RelaunchCover.Outcome {
        RelaunchCover.outcome(phase: model.phase, isBeingPutBack: model.isBeingPutBack)
    }

    /// Disconnect on the cover. A failure between attempts was read there, so the picker must not raise it again.
    private func leaveLaunchCover() {
        if let message = model.failureMessage { acknowledgedFailure = message }
        model.disconnect()
        withAnimation(Motion.settle) { holdsLaunch = false }
    }

    /// The same floor as a tap, from the launch, then the first picture, then the check and the fade, so the screen under the cover has loaded before it goes.
    func finishLaunchCover() async {
        try? await Task.sleep(for: .seconds(max(0, Self.connectingShownFor - launchStartedAt.elapsedSeconds())))
        let giveUp = ContinuousClock.now + .seconds(Self.connectingSlowAfter / 4)
        while !PictureArrival.hasArrived(framesNow: model.frameArrived, framesAtStart: 0),
              model.activeSession?.mode != .workspace, ContinuousClock.now < giveUp {
            try? await Task.sleep(for: .milliseconds(50))
        }
        let pictureHasArrived = PictureArrival.hasArrived(framesNow: model.frameArrived, framesAtStart: 0)
        if RelaunchCover.playsFinish(pictureHasArrived: pictureHasArrived, drawsNoPicture: model.activeSession?.mode == .workspace) {
            withAnimation(.easeOut(duration: 0.12)) { launchConnected = true }
            try? await Task.sleep(for: .seconds(Self.connectingSuccessShownFor))
        }
        withAnimation(Self.connectingFade) { holdsLaunch = false }
    }

    var connectingOverlay: some View {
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
        .environment(\.computerFrame, model.computerFrame(ofHost: connectingHostID))
        .modifier(MacGrowFromCard(origin: connectingOrigin, macOrigin: connectingMacOrigin, isReturning: connectingIsReturning, onLanded: { connectingIsTravelling = false }) {
            if let hostID = connectingHostID {
                MacCard(
                    hostID: hostID, name: model.macName(hostID: hostID),
                    detail: String(localized: "Connecting…"), status: .online,
                    frame: model.computerFrame(ofHost: hostID),
                    footerHeight: MacCard.shortcutsHeight, showsMac: false)
            }
        })
        .opacity(connectingIsFading ? 0 : 1)
        // Stops taking taps as soon as it starts leaving: opacity is a paint, not a permission. While up it keeps hit testing so a tap during a handshake cannot start a second connection.
        .allowsHitTesting(!connectingIsFading && !connectingIsReturning)
        .transition(connectingOrigin == nil ? .opacity : .identity)
    }

    /// The step a connecting screen is on. Ready is still waiting for the first picture.
    var connectingStep: Int {
        switch model.phase {
        case .handshaking: 1
        case .ready: 2
        default: 0
        }
    }

    func beginConnecting() {
        guard !holdsLaunch else { return connectingLog.notice("connecting screen skipped: the launch cover is up") }
        guard !coversPairing, !model.isAddingMac else { return connectingLog.notice("connecting screen skipped: pairing guide covers it") }
        // A resume gets no card: a picture is already on screen.
        guard !model.isBeingPutBack else { return connectingLog.notice("connecting screen skipped: session is being put back") }
        if !showsConnecting {
            connectingOrigin = model.connectingCover.origin
            connectingMacOrigin = model.connectingCover.macOrigin
            connectingIsTravelling = connectingOrigin != nil && !reduceMotion
        }
        connectingHostID = model.currentHostID
        connectingIsReturning = false
        model.connectingCover.origin = nil
        model.connectingCover.macOrigin = nil
        connectingLog.notice("connecting screen shown, phase \(model.phase.logName, privacy: .public)")
        // Already up means a dial passing between two states: keep the picture rather than blink to black.
        connectingPicture = model.currentHostID.flatMap(WallpaperStore.cached(hostID:)) ?? (showsConnecting ? connectingPicture : nil)
        if connectingPicture == nil { loadConnectingPicture(hostID: model.currentHostID) }

        connectingDismissTask?.cancel()
        connectingDismissTask = nil
        connectingSince = MonotonicStamp()
        framesAtConnect = model.frameArrived
        connectingFailure = nil
        connectingIsSlow = false
        connectingDidSucceed = false
        connectingIsFading = false

        slowTask?.cancel()
        slowTask = Task {
            try? await Task.sleep(for: .seconds(Self.connectingSlowAfter))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.settle) { connectingIsSlow = true }
        }

        // Opening out of a card starts as the card, so there is nothing to fade in.
        withAnimation(connectingOrigin == nil || reduceMotion ? .easeOut(duration: 0.12) : nil) { showsConnecting = true }
    }

    func dismissConnecting() {
        // Mark the failure seen before the card fades: the phase stays `.failed` until the next attempt, so the picker's alert would fire for the same message.
        acknowledgedFailure = model.failureMessage
        connectingSince = nil
        slowTask?.cancel()
        slowTask = nil
        scheduleConnectingFade(after: 0, allowFailure: true)
    }

    /// The session's own disconnect: the socket is open and the handshake half-done, so closing only the card would leave it running.
    func cancelConnecting() {
        model.disconnect()
        dismissConnecting()
    }

    /// At once, without the floor: the code entry under these screens already has the keyboard.
    func uncoverPairingCode() {
        if holdsLaunch { withAnimation(Self.connectingFade) { holdsLaunch = false } }
        guard showsConnecting else { return }
        connectingSince = nil
        slowTask?.cancel()
        slowTask = nil
        scheduleConnectingFade(after: 0)
    }

    /// A floor so the card can be read: the connection it covers finishes before anyone registers it started.
    func endConnecting() {
        slowTask?.cancel()
        slowTask = nil
        framesAtConnect = nil

        // `isConnectingPhase` and `model.phase` are observed separately and onChange order is not promised, so read the source of truth here.
        if case .failed(let message) = model.phase {
            connectingDismissTask?.cancel()
            connectingDismissTask = nil
            withAnimation(reduceMotion ? .easeOut(duration: 0.16) : Motion.settle) {
                connectingIsFading = false
                connectingDidSucceed = false
                connectingFailure = message
            }
            return
        }

        guard connectingFailure == nil else { return }

        guard let since = connectingSince else { return }
        let remaining = max(0, Self.connectingShownFor - since.elapsedSeconds())
        // The steps need their time to roll before success is shown, so the connected state waits out the floor too.
        scheduleConnectingFade(after: remaining, celebrating: model.phase == .ready)
    }

    /// Runs the fade before removing the view: a removal transition let one transaction swallow the other.
    func scheduleConnectingFade(after delay: TimeInterval, allowFailure: Bool = false, celebrating: Bool = false) {
        connectingDismissTask?.cancel()
        connectingDismissTask = Task {
            let ranItsLength = await runConnectingLeave(after: delay, allowFailure: allowFailure, celebrating: celebrating)
            // Whoever called this leave off set the task to nil, or to the leave that replaced it.
            let anotherLeaveBegan = Task.isCancelled && connectingDismissTask != nil
            finishConnectingLeave(ConnectingOverlay.leaveEnd(ranItsLength: ranItsLength, anotherLeaveBegan: anotherLeaveBegan))
        }
    }

    /// False when it was called off, or a failure took the card first.
    private func runConnectingLeave(after delay: TimeInterval, allowFailure: Bool, celebrating: Bool) async -> Bool {
        do {
            if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
            guard allowFailure || connectingFailure == nil else { return false }

            if celebrating {
                connectingIsSlow = false
                withAnimation(reduceMotion ? .easeOut(duration: 0.16) : Motion.settle) { connectingDidSucceed = true }
                try await Task.sleep(for: .seconds(Self.connectingSuccessShownFor))
                guard connectingFailure == nil else { return false }
            }

            // Given up on: back into the card it came out of, where a success fades into the session.
            let goesBack = allowFailure && connectingOrigin != nil && !reduceMotion
            if goesBack { connectingIsReturning = true } else { withAnimation(Self.connectingFade) { connectingIsFading = true } }
            try await Task.sleep(for: .seconds(goesBack ? 0.45 : Self.connectingFadeDuration))
            return !Task.isCancelled
        } catch {
            return false
        }
    }

    private func finishConnectingLeave(_ end: ConnectingOverlay.LeaveEnd) {
        let overlay = ConnectingOverlay(isShown: showsConnecting, isFading: connectingIsFading, isReturning: connectingIsReturning).after(end)
        // Opacity is already zero: removing without a transition avoids a second invisible animation holding the full-screen hit target.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { showsConnecting = overlay.isShown }
        connectingIsFading = overlay.isFading
        connectingIsReturning = overlay.isReturning
        guard end == .finished else { return }
        connectingSince = nil
        connectingIsSlow = false
        connectingDidSucceed = false
        connectingDismissTask = nil
    }

    func loadConnectingPicture(hostID: String?) {
        guard let hostID else { return }
        Task {
            let prepared = await WallpaperStore.loadPrepared(hostID: hostID)
            guard showsConnecting, let prepared else { return }
            withAnimation(.easeOut(duration: 0.25)) { connectingPicture = prepared }
        }
    }
}
