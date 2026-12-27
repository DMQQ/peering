import Foundation
import PeeringKit
import RemoteCore
import UIKit

extension SessionLifecycle.Moment {
    static var now: Self { Self(instant: .now, date: Date()) }
}

/// The one place the lifecycle's effects are performed. Whatever moves the session sends it an event here, and nothing else dials on its own, arms or cancels the wait, closes a dial, or writes what the next launch opens on.
extension MacSession {
    func handle(_ event: SessionLifecycle.Event) {
        let before = lifecycle
        perform(advance(event), since: before)
    }

    /// Moves the lifecycle and hands back what it asked for, for a caller with something to show before acting on it.
    /// Assigned only when it changed: the poll sends an event twice a second, and every assignment redraws whatever reads a flag.
    func advance(_ event: SessionLifecycle.Event) -> [SessionLifecycle.Effect] {
        var next = lifecycle
        let effects = next.handle(event, at: .now)
        if next != lifecycle {
            if next.state.logText != lifecycle.state.logText {
                logDiagnostic("lifecycle: \(lifecycle.state.logText) to \(next.state.logText) on \(event.logText)")
            }
            lifecycle = next
        }
        return effects
    }

    /// The dial goes last whatever its place in the list: making it moves the lifecycle onto the object the dial builds, and what is left to do here would be done by an object that no longer holds it.
    func perform(_ effects: [SessionLifecycle.Effect], since before: SessionLifecycle) {
        var asked: SessionLifecycle.Dial?
        var toldCard = false
        for effect in effects {
            switch effect {
            case .dial(let dial): asked = dial
            case .scheduleRedial(let wait): scheduleRedial(after: wait)
            case .cancelRedial: cancelRedial()
            case .closeDial: closeDial(since: before)
            case .tellActivity(let card):
                tellActivity(card)
                toldCard = true
            // Each dial still builds its own object, which carries nothing a connection the person opened should not have.
            case .clearCarriedState: break
            case .setRestoresAtLaunch(let restores): setRestoresAtLaunch(restores)
            }
        }
        noteGivingUp(since: before)
        // A dial the app announced is being made by whoever announced it. See ``SessionModel/connect(to:replacing:timeout:racingRelay:intent:)``.
        guard let asked, asked.intent.isAskedForByLifecycle else { return }
        // The card goes stale 45 seconds after it was last told, and a run of redials outlasts that.
        if !toldCard, lifecycle.activityCard == .reconnecting { tellActivity(.reconnecting) }
        // Only a dial made after the ladder gave up keeps the end that giving up reported. See ``SessionResume/endStaysReported(afterRetryOf:wasReported:)``.
        telemetry = telemetry.carriedToRetry(afterGivingUp: before.hasGivenUpResuming)
        if !redial(asked) { handle(.dialUnavailable) }
    }

    /// False when nothing reaches the Mac now, which the lifecycle answers with its next rung.
    private func redial(_ dial: SessionLifecycle.Dial) -> Bool {
        // No handshake means no Mac to dial (a mistyped first pairing ID).
        guard let hostID else { return false }
        let decision = model.routeDecision(.automatic, hostID: hostID, name: hostName)
        guard let route = decision.dial else { return false }
        logEvent("Redialling by \(String(describing: decision.plan)) (interface \(model.networkContext.interface))")
        return model.connect(route, replacing: self, intent: dial.intent)
    }

    private func scheduleRedial(after wait: Duration) {
        redialTask?.cancel()
        if lifecycle.isReconnecting {
            let ladder = lifecycle.ladder
            let rungs = hasBeenReady ? ladder.resumeDelays.count : ladder.firstConnectionDelays.count
            logEvent("Reconnecting: attempt \(reconnectAttempt) of \(rungs) in \(wait.formatted())")
        }
        redialTask = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard let self, !Task.isCancelled else { return }
            self.redialTask = nil
            self.handle(.redialTimerFired(pictureInPictureIsActive: SessionPiP.shared.isActive))
            if case .waiting(.held, _) = self.lifecycle.state {
                CrashLog.note("redial held until the app is in front · \(self.hostID ?? "unknown")")
            }
        }
        // The phone's network may have moved unnoticed (nothing was being put back) and a relay socket can hang for the whole silence watchdog. Asked here because this is the only place a wait begins, deferred a turn because the answer can dial. Only for a Mac being put back.
        if lifecycle.isReconnecting, isResumingAfterDrop {
            Task { @MainActor [model] in model.considerNetworkChange() }
        }
    }

    private func cancelRedial() {
        redialTask?.cancel()
        redialTask = nil
    }

    /// The wire's goodbye is nobody's by the time it arrives, so it is shown from here. A quiet dial showed nothing and still does.
    private func closeDial(since before: SessionLifecycle) {
        connectTask?.cancel()
        connectTask = nil
        dialRace?.cancel()
        wire?.disconnect()
        wire = nil
        if !before.isQuietDial { show(.disconnected, from: phase, since: before) }
    }

    /// The card describes the Mac on screen only: there is one Activity for the app, so a background Mac's news would take the card from the Mac the person is looking at. That news is a banner's job (``SessionNotifier``).
    func tellActivity(_ card: SessionLifecycle.ActivityCard) {
        guard isActive else { return }
        SessionActivity.shared.tell(
            card,
            hostName: shownName ?? hostPlatform.adapt(String(localized: "the Mac")),
            startedAt: sessionStartedAt,
            path: Self.activityPath(connectionPath)
        )
    }

    private func setRestoresAtLaunch(_ restores: Bool) {
        let anotherMacIsOpen = model.sessions.contains { $0 !== self && $0.isLive }
        guard SessionResume.writesRestoreAtLaunch(restores, anotherMacIsOpen: anotherMacIsOpen) else { return }
        UserDefaults.standard.set(restores, forKey: SessionModel.resumeKey)
    }

    /// A ladder running out changes no phase, so what follows from it is done here. Not for the comeback watch, whose failed dial ends where it began.
    private func noteGivingUp(since before: SessionLifecycle) {
        guard lifecycle.hasGivenUpResuming, !before.hasGivenUpResuming, !before.isQuietDial else { return }
        logEvent("Gave up reconnecting")
        reportEnd(telemetry.pendingEnd ?? .error)
        // The screen is about to leave, so the last picture the non-deliberate teardown kept for the retry goes too. Its layer stays attached: a comeback dial can return to a screen that was never taken down. A background Mac shares the active Mac's renderer and must not clear it.
        if isActive { renderer.endStream() }
    }

    /// For an object another has replaced, or that the model let go of. Whatever still holds it (a file preview, a pending close) holds a husk: left running, it armed its own ladder from its wire's goodbye and dialled a second session beside the one that replaced it.
    func retire() {
        logDiagnostic("retired while \(lifecycle.state.logText)")
        cancelRedial()
        videoPoll?.cancel()
        videoPoll = nil
        pictureResumeWatchdog?.cancel()
        pictureResumeWatchdog = nil
        connectTask?.cancel()
        connectTask = nil
        dialRace?.cancel()
        wire?.disconnect()
        wire = nil
        lifecycle = SessionLifecycle()
    }
}
