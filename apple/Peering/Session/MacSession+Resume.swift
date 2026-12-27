import Foundation
import PeeringKit
import Observation
import RemoteCore
import SwiftUI
import UIKit
import os

extension MacSession {
    /// Neither the phase nor ``isLive`` can tell a drop from a first connection, or one just landed from a ladder that has run out; `hasGivenUpResuming` is that distinction. The rule lives in ``SessionResume``, where it can be tested.
    var isResumingAfterDrop: Bool {
        SessionResume.isUnderWay(
            hasBeenReady: hasBeenReady,
            userEndedDeliberately: userEndedDeliberately,
            hasGivenUpResuming: hasGivenUpResuming,
            isReconnecting: isReconnecting,
            phase: phase
        )
    }

    /// `.ready` is excluded by name because every other flag stays true through it. The user's word ends it: `isComingBack` is cleared only where a ladder runs out, so a Quit tapped mid-resume left the screen saying it was reconnecting with nothing to press to leave.
    var isBeingPutBack: Bool {
        guard phase != .ready, !userEndedDeliberately else { return false }
        return isResumingAfterDrop || isComingBack
    }

    private var hasReconnectWindowPassed: Bool {
        var isAwaitingCode = false
        if case .confirming = phase { isAwaitingCode = true }
        return ReconnectWindow.hasPassed(since: reconnectingSince, now: .now, window: SessionModel.reconnectWindow, isAwaitingCode: isAwaitingCode)
    }

    /// The `wire == nil` guard stops the retry and the browser both starting an attempt, since the wire is assigned synchronously in ``SessionModel/connect(to:)``.
    func resumeIfNeeded() {
        CrashLog.note("resume check · \(hostID ?? "unknown") · phase \(phase) · attempt \(reconnectAttempt)")
        guard wire == nil, !phase.holdsSession else {
            if phase.holdsSession { stopReconnecting() }
            return
        }
        // Only a Mac that was actually connected: an attempt that failed at the handshake has ended, and the failure card is for that. And never one the person closed, which stays in the list until the next dial.
        guard SessionResume.mayRedial(hasBeenReady: hasBeenReady, isReconnecting: isReconnecting, userEndedDeliberately: userEndedDeliberately) else { return }
        guard UserDefaults.standard.bool(forKey: SessionModel.resumeKey) else {
            // Nothing will put this Mac back, so clear the claim: otherwise `isReconnecting` stays set with no task behind it and the Mac holds a session slot and tab for the rest of the launch.
            stopReconnecting()
            return
        }
        guard let hostID else {
            // No handshake means no Mac to dial (a mistyped first pairing ID), so nothing to retry.
            stopReconnecting()
            return
        }

        let decision = model.routeDecision(.automatic, hostID: hostID, name: hostName)
        guard let dial = decision.dial else { return scheduleReconnect() }
        stopReconnecting()
        model.isResuming = true
        logEvent("Redialling by \(String(describing: decision.plan)) (interface \(model.networkContext.interface))")
        model.reconnect(self, by: dial)
    }

    /// The wait is a wall clock and the app is not running for most of it, so a phone put away mid-resume comes back with part of a rung spent. Called as the app comes to the front.
    func resumeWithoutWaiting() {
        guard reconnectTask != nil, let hostID, model.routeAddresses(hostID: hostID).canDialNow else { return }
        stopReconnecting()
        resumeIfNeeded()
    }

    /// A resume gets the shorter ladder, chosen here because it must match the counter: `reconnectAttempt` indexes into whichever ladder is used.
    func scheduleReconnect() {
        guard reconnectTask == nil else { return }
        // A Mac already given up on is not dialled again: the window can end an episode before the counter runs out, and the failures from the attempt it cut would start the ladder over.
        guard !hasGivenUpResuming else { return }
        // Not `isResumingAfterDrop`, which reads `isReconnecting`, only set below: at the moment of a drop it is false and the drop would get the slow ladder.
        let resuming = hasBeenReady && !userEndedDeliberately
        let delays = resuming
            ? SessionModel.resumeReconnectDelays
            : SessionModel.reconnectDelays
        // The clock starts at the first rung and is carried across every dial, so it measures the episode, not the attempt.
        if hasBeenReady, reconnectingSince == nil { reconnectingSince = .now }
        guard reconnectAttempt < delays.count, !hasReconnectWindowPassed else {
            giveUpOnReconnecting()
            return
        }
        let delay = delays[reconnectAttempt]
        reconnectAttempt += 1
        logEvent("Reconnecting: attempt \(reconnectAttempt) of \(delays.count) in \(delay.formatted())")
        isReconnecting = true
        let (seconds, attoseconds) = delay.components
        nextReconnectAt = Date().addingTimeInterval(Double(seconds) + Double(attoseconds) / 1e18)
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled else { return }
            self.reconnectTask = nil
            self.nextReconnectAt = nil
            // Coming back to the front dials: `SessionModel.enteringForeground()` runs `resumeIfNeeded()` for every Mac.
            guard BackgroundRedial.mayDialFromTimer(
                appIsBackground: UIApplication.shared.applicationState == .background,
                pictureInPictureIsActive: SessionPiP.shared.isActive
            ) else {
                CrashLog.note("redial held until the app is in front · \(self.hostID ?? "unknown")")
                return
            }
            self.resumeIfNeeded()
        }

        // The phone's network may have moved unnoticed (nothing was being put back) and a relay socket can hang for the whole silence watchdog. Asked here because this is the only place a wait begins, deferred a turn because the answer can dial. Only for a Mac being put back.
        if isResumingAfterDrop {
            Task { @MainActor [model] in model.considerNetworkChange() }
        }
    }

    /// Without resetting the backoff: resetting it turns a failing reconnect into a permanent loop with delays never past the first second. Only `.ready` clears it.
    func stopReconnecting() {
        reconnectTask?.cancel()
        reconnectTask = nil
        nextReconnectAt = nil
        isReconnecting = false
    }

    /// Called from the poll this session runs while being put back, the one thing still ticking when a dial has stopped answering: every other end is reached by a failure arriving, and a Mac that never answers sends none.
    func giveUpAfterReconnectWindow() {
        guard hasReconnectWindowPassed else { return }
        sessionLog.error("no answer from the Mac in \(Int(SessionModel.reconnectWindow))s, giving up")
        giveUpOnReconnecting()
    }

    /// A Mac restarting can take longer than any ladder, and Bonjour only reports one that left and came back. Each tick is one dial, skipped while another is in flight or the app is not in front, and the loop ends the moment a session is up or the user ends it.
    private func startComebackPolling() {
        comebackTask?.cancel()
        guard hasBeenReady, !userEndedDeliberately else { return }
        comebackTask = Task { [weak self] in
            while self?.gaveUpAt?.isWithin(seconds: SessionModel.comebackWindow) == true {
                try? await Task.sleep(for: SessionModel.comebackPollInterval)
                guard !Task.isCancelled, let self, self.hasGivenUpResuming, !self.userEndedDeliberately else { return }
                guard self.wire == nil, self.connectTask == nil,
                      BackgroundRedial.mayDialFromTimer(
                        appIsBackground: UIApplication.shared.applicationState == .background,
                        pictureInPictureIsActive: SessionPiP.shared.isActive
                      )
                else { continue }
                self.resumeIfNeeded()
            }
        }
    }

    /// One end for both ways a ladder finishes: out of rungs, or out of time.
    private func giveUpOnReconnecting() {
        logEvent("Gave up reconnecting")
        reportEnd(telemetry.pendingEnd ?? .error)
        stopReconnecting()
        let secondsThisRunTook = reconnectingSince.map { MonotonicStamp($0).elapsedSeconds() } ?? 0
        reconnectingSince = nil
        // A restoration that never got its answer ends like one that failed: the persisted request goes, so the next launch does not open this again.
        if !hasBeenReady, isComingBack {
            UserDefaults.standard.set(false, forKey: SessionModel.resumeKey)
        }
        // And the flag a cold launch set: nothing will dial this Mac again this launch, so the header would describe an attempt that no longer exists.
        isComingBack = false
        // Running out is when the app stops behaving like a session coming back: this flag turns the remote screen over to the picker. The banner is not re-posted because `SessionAwareness` refuses a repeat of the phase it is in.
        hasGivenUpResuming = true
        // Kept for a give-up that belongs to the watch already running: each failed comeback dial gives up again, and a fresh stamp each time made the polling endless.
        if !SessionResume.keepsComebackStamp(
            secondsSinceGaveUp: gaveUpAt?.elapsedSeconds(), secondsThisRunTook: secondsThisRunTook, window: SessionModel.comebackWindow
        ) {
            gaveUpAt = MonotonicStamp()
        }
        // A dial still in flight is ended here; it reports `.disconnected`, which the guard at the top of ``scheduleReconnect()`` stops from arming another rung.
        connectTask?.cancel()
        connectTask = nil
        dialRace?.cancel()
        wire?.disconnect()
        wire = nil
        startComebackPolling()
        // The screen is about to leave and no replacement stream will reuse its display, so this releases the attachment that non-deliberate teardown kept for the retry. A background Mac shares the active Mac's renderer and must not detach it.
        if isActive { renderer.detach() }
        // The Live Activity must be told directly: a ladder running out changes no phase, so `sessionMoved` never runs and the card would stay on Reconnecting. Only for the Mac on screen.
        if isActive {
            SessionActivity.shared.sessionDropped(
                hostName: shownName ?? hostPlatform.adapt(String(localized: "the Mac")),
                startedAt: nil,
                path: Self.activityPath(connectionPath)
            )
        }
    }
}
