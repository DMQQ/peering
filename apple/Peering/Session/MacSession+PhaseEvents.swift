import PeeringKit
import RemoteCore
import SwiftUI

extension MacSession {
    func apply(phase: ClientSession.Phase, ofDial dial: Int) {
        // By name: described, a phase prints the pairing code it carries into a breadcrumb that is exported.
        CrashLog.note("phase \(phase.logName) · \(hostID ?? "unknown")\(isReconnecting ? " (reconnecting)" : "")")
        // A wire that was replaced or closed has nothing more to say about this session. Applied, the goodbye of one the person had closed put an error over the picker, and a late one armed a second ladder.
        guard lifecycle.showsPhase(ofDial: dial) else { return }
        // Read before the lifecycle moves: what is said about a transition is about where the session came from as well as where it landed.
        let previous = self.phase
        let before = lifecycle
        // Before the report is handled, which counts the stretch this closes against ``DropStreak``.
        if previous == .ready, phase != .ready { noteLeavingReady() }
        let effects = advance(.wire(phase, dial: dial, failure: failure(for: phase)))
        if lifecycle.showsWireReport(since: before) { show(phase, from: previous, since: before) }
        // Released once another dial is owed or watched for: the object is finished with, since `ClientSession.fail` cancels the control connection, video socket, datagram lane and relay proxy before emitting this phase. One that ended the session is kept for what it knows about why.
        if lifecycle.isReconnecting || lifecycle.hasGivenUpResuming { releaseFinishedWire() }
        perform(effects, since: before)
    }

    /// What ended the attempt, for the lifecycle to judge: asked of this Mac's own wire, since a failure belongs to the dial that met it.
    private func failure(for phase: ClientSession.Phase) -> SessionLifecycle.Failure? {
        guard case .failed = phase, let wire else { return nil }
        let ran = telemetry.lastStretchSeconds
        let picture = DropStreak.pictureSeconds(
            ranSeconds: ran,
            firstPictureMilliseconds: wire.videoDeliveryRecord.firstPictureMilliseconds,
            lastFrameAgeMilliseconds: wire.failureDiagnosis?.lastFrameAgeMilliseconds
        )
        return SessionLifecycle.Failure(reason: wire.failureReason, ranSeconds: ran, pictureSeconds: picture)
    }

    /// - Parameter before: the lifecycle before whatever is being shown moved it.
    func show(_ phase: ClientSession.Phase, from previous: ClientSession.Phase, since before: SessionLifecycle) {
        // A Mac the comeback watch dialled, behind whatever was on screen, arrives or asks for its code as the session on screen, like any Mac put back.
        if before.isQuietDial, phase.holdsSession { model.activateSession(id) }
        // The stall belongs to the session that was ready; a new phase starts it over.
        linkIsStalled = false
        if !phase.holdsSession {
            forgetUnansweredAgentRequests()
            forgetUnansweredTerminalRequests()
        }
        var isCapped = false
        if case .ended(.keepsDropping, _, _) = lifecycle.state { isCapped = true }
        if previous == .ready, case .failed = phase { noteDropped(capped: isCapped) }
        failureCause = isCapped ? nil : wire?.failureCause
        // The retries stop at the cap and the person is told why, in place of the sentence the wire sent.
        self.phase = isCapped
            ? .failed(String(localized: "Connection keeps dropping. Check that the computer is awake and on a good network, then try again."))
            : FailureText.localized(phase, cause: failureCause, platform: hostPlatform)
        // Trap: a goodbye is shown twice, by the wire's report and then by the dial being closed, which wrote "Disconnected" to the system log twice at every ending. The session's own notes are left as they were.
        logPhase(phase, toSystemLog: !(phase == .disconnected && previous == .disconnected))

        switch phase {
        case .ready:
            if connectionPath == .lan, let hostID { model.lanUpgradeLedger.reachedLAN(hostID: hostID) }
            reportLockToWidget()
            announceReady()
            recordReady(previous: previous, since: before)
        case .failed(let message):
            noteFailure(message)
        case .disconnected:
            videoStatus = String(localized: "Disconnected")
        case .idle, .connecting, .handshaking, .confirming:
            break
        }
        if phase != .ready { sessionStartedAt = nil }

        announce(from: previous, to: phase)
        if !phase.holdsSession { releaseLatchedModifiers() }
    }

    private func noteFailure(_ message: String) {
        if SessionResume.reportsDialFailure(endAlreadyReported: telemetry.endReported) {
            reportConnectFailure(appState: Analytics.name(of: UIApplication.shared.applicationState))
        }
        // After the dial's own failure is reported, since an end already reported silences it. A failure the lifecycle will not redial after is the end of the session.
        if case .ended(.failed, _, _) = lifecycle.state { reportEnd(telemetry.pendingEnd ?? .error) }
        videoStatus = hostPlatform.adapt(String(localized: "Stopped: \(HostWireText.localized(message))"))
    }

    private func noteLeavingReady() {
        // Read before `finishSessionHistory()` and the teardown below, both of which take a piece of it. Only a relay session ending without the user ending it is recorded (``SessionModel/relaySessionDropped``); a LAN drop is not, since the relay cannot have cut it. Read from this Mac's own record because the flag below is cleared on the way past (``MacSession/userEndedDeliberately``).
        let relayDropped = !userEndedDeliberately && sessionPath?.current == .relay
        if relayDropped {
            model.relaySessionDropped = true
        }
        askRelayAllowance(afterRelayDrop: relayDropped)
        closeStretch()
        finishSessionHistory()
    }

    private func announceReady() {
        model.reloadPairedHostIDs()
        // A handshake reaching `.ready` has just established or confirmed a pin, one of the few moments the paired list can change.
        model.publishKnownMacs()
        // Also when this Mac's own ID becomes known, which the widget's list is keyed by. See ``SessionModel/publishOpenMacs()``.
        model.publishOpenMacs()
        applyInitialQuality()
        sendStreamChoices()
        wire?.sendTerminal(.list)
        refreshAgentSessions()
        // Every arrival at `.ready`: the Mac keeps a scope only for the connection that made it, so a reconnect must announce this phone's id again.
        openFileScope()
        model.sendPushToken()
        // This session registers the token afresh, so a forget still owed to this Mac would undo it.
        if let hostID { PushForgetDebtStore.shared.clear(hostID) }
        // Every arrival at `.ready`, a reconnect included: the Mac on the other end has no memory of the one before. See ``pendingSourceReassertion``.
        pendingSourceReassertion = true
        hostAudioAsked = nil
        syncHostAudio()
    }

    /// - Parameter before: the lifecycle as the dial arrived, which tells a reconnect from a connection and how many rungs it took.
    private func recordReady(previous: ClientSession.Phase, since before: SessionLifecycle) {
        // Cleared so a drop followed by a working reconnect cannot label a refusal an hour later as the relay cutting something.
        model.relaySessionDropped = false
        // Restarted on every arrival: a reconnect emits `.ready` again, and elapsed time kept counting through it would describe a session that no longer exists.
        guard previous != .ready else { return }
        sessionStartedAt = Date()
        // Again: the publish in ``announceReady()`` ran before there was a start time, and the widget drew no clock.
        model.publishOpenMacs()
        // The figure the last connection ended on (seconds, when it was measured as the link died or the app was frozen) stood as this one's ping until the first answer, a second in.
        latencyMilliseconds = nil
        pathLatencyMilliseconds = nil
        pathLatencyIsDirect = false
        latencyIsPoor = false
        noteReady(hadBeenReady: before.hasBeenReady, afterAttempts: before.reconnectAttempt)
        beginSessionHistory(resuming: before.hasBeenReady)
        if let id = hostID {
            model.lastConnectedAt[id] = Date()
            if let data = try? JSONEncoder().encode(model.lastConnectedAt) {
                UserDefaults.standard.set(data, forKey: "hostLastConnectedAt")
            }
            model.publishKnownMacs()
        }
    }

    private func releaseFinishedWire() {
        connectTask?.cancel()
        connectTask = nil
        wire = nil
    }

    private func announce(from previous: ClientSession.Phase, to phase: ClientSession.Phase) {
        // Every Mac, unlike the card: a banner is about a Mac the user is not looking at. Keyed by host so two Macs' banners queue rather than replace each other. See ``SessionAwareness/Notification/hostID``.
        model.notifier.sessionMoved(
            from: previous,
            to: phase,
            hostName: shownName ?? hostPlatform.adapt(String(localized: "the Mac")),
            hostID: hostID,
            deliberate: userEndedDeliberately,
            resuming: isResumingAfterDrop
        )
        // Held open as long as there is a session, so the socket outlives the app being on screen. Started before the card, which is worthless if its session was already suspended. See ``SessionAudio``.
        if phase.holdsSession {
            SessionAudio.shared.begin()
        } else {
            releaseSessionAudioIfUnheld()
        }
        // Only the Mac the card follows pushes to it.
        if isActive, phase == .ready { LiveActivityTokens.shared.sendAll(to: wire) }
    }

    /// The keepalive is one for the app. Ended with any session's end, it left the Macs still open to be suspended with the app.
    func releaseSessionAudioIfUnheld() {
        guard !model.sessions.contains(where: { $0.phase.holdsSession }) else { return }
        SessionAudio.shared.end()
    }

    private func releaseLatchedModifiers() {
        privacyModeEnabled = false
        hostSettings = nil
        // The modifiers are held on the Mac on screen, so another Mac's end says nothing about them.
        if isActive { noteLatchedModifiersLost() }
    }

    func noteLatchedModifiersLost() {
        // The buttons stop claiming a modifier once its link is gone, since the release cannot travel back. The window server keeps the flag until a real key-up, so the Mac may still hold it, which is why this says so.
        if !model.latchedModifiers.isEmpty {
            append(note: hostPlatform.adapt(String(localized: "The connection ended while \(model.latchedModifiers.label) was held on the Mac. It may still be held there.")))
        }
        model.latchedModifiers = []
    }
}
