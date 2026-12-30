import PeeringKit
import RemoteCore
import SwiftUI

extension MacSession {
    /// Mapped because the raw values differ on purpose: this one is shouted at a diagnostics panel, the card's is set in a chip.
    static func activityPath(_ path: ConnectionPath?) -> SessionActivityAttributes.Path? {
        switch path {
        case .lan: return .lan
        case .relay: return .relay
        case .direct: return .direct
        case nil: return nil
        }
    }

    /// The record is filed first because everything it describes is cleared below, and the player is released because its `deinit` stops the engine.
    /// - Parameter unpairing: the person forgot this Mac, and the caller asks it to unpair this phone instead.
    func endSession(deliberate: Bool, unpairing: Bool = false) {
        // First, since the record filed below says who ended it. An end the app made owes a redial from here, and leaves a Mac the person had closed as it was.
        handle(deliberate ? .personEnded : .appEndedSession)
        // Its paths can be fetched only through this session; a session ended to be resumed keeps them.
        if deliberate, isActive { model.receivedFiles.clear() }
        logEvent(deliberate ? "Disconnect pressed, closing the connection" : "Session ended by the app, to be resumed")
        finishSessionHistory()
        connectTask?.cancel()
        connectTask = nil
        dialRace?.cancel()
        let leaving = wire
        if deliberate {
            // The push-to-start token outlives the card, and a Mac that keeps it can raise a new one with an alert for a phone that said goodbye.
            LiveActivityTokens.shared.release(leaving)
            if !unpairing { tellMacToForgetPushToken(through: leaving) }
        } else {
            leaving?.disconnect()
        }
        wire = nil
        forgetUnansweredAgentRequests()
        forgetUnansweredTerminalRequests()
        videoPoll?.cancel()
        videoPoll = nil
        sound.release()
        connectionPath = nil
        sessionStartedAt = nil
        picturePaused = false
        pictureResumeWatchdog?.cancel()
        pictureResumeWatchdog = nil
        previewViewers = 0
        filePreview = nil
        showEndedByThisEnd()
    }

    /// The person's no to a pairing code. The Mac ends the session too, and without this its goodbye read as a lost connection.
    func endByDecliningPairing() {
        let before = lifecycle
        handle(.personEnded)
        show(.disconnected, from: phase, since: before)
    }

    /// The wire's goodbye is not shown once the lifecycle has moved on, so what it used to clear is cleared here.
    private func showEndedByThisEnd() {
        phase = .disconnected
        failureCause = nil
        videoStatus = String(localized: "Disconnected")
        linkIsStalled = false
        privacyModeEnabled = false
        hostSettings = nil
        releaseSessionAudioIfUnheld()
    }

    /// A Mac that was not told, because the session had already dropped or the request did not get out, is owed the forget and told later by a quiet connection. See ``SessionModel/deliverOwedPushForgets()``.
    private func tellMacToForgetPushToken(through leaving: ClientSession?) {
        guard let hostID, model.pins.hostIDs.contains(hostID) else {
            leaving?.disconnectAfterForgettingPushToken()
            return
        }
        guard let leaving else {
            model.pushForgetFinished(hostID: hostID, outcome: .notTold(.notReady))
            return
        }
        leaving.disconnectAfterForgettingPushToken { [weak model] outcome in
            Task { @MainActor in model?.pushForgetFinished(hostID: hostID, outcome: outcome) }
        }
    }

    /// Everything goes through the session's coalescer, so the rules about what may be merged and what must never be dropped live in one place.
    func send(_ command: RemoteCommand) {
        logIfItChangesWhatIsShown(command)
        wire?.send(command)
    }

    func append(note: String) {
        notes.append(note)
        if notes.count > 12 { notes.removeFirst(notes.count - 12) }
        if activeSessionHistoryID != nil {
            activeSessionLogs.append(Self.stamp(note))
            if activeSessionLogs.count > Self.sessionLogLimit {
                activeSessionLogs.removeFirst(activeSessionLogs.count - Self.sessionLogLimit)
            }
        }
    }
}
