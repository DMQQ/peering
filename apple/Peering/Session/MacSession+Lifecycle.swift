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
    func endSession(deliberate: Bool) {
        userEndedDeliberately = deliberate
        // Its paths can be fetched only through this session; a session ended to be resumed keeps them.
        if deliberate, isActive { model.receivedFiles.clear() }
        logEvent(deliberate ? "Disconnect pressed, closing the connection" : "Session ended by the app, to be resumed")
        finishSessionHistory()
        connectTask?.cancel()
        connectTask = nil
        // Cleared here rather than in `stopReconnecting()`, which every rung calls before dialling: this is the end of the episode, and that is not.
        reconnectingSince = nil
        stopReconnecting()
        dialRace?.cancel()
        let leaving = wire
        if deliberate {
            // The push-to-start token outlives the card, and a Mac that keeps it can raise a new one with an alert for a phone that said goodbye.
            LiveActivityTokens.shared.release(leaving)
            leaving?.disconnectAfterForgettingPushToken()
        } else {
            leaving?.disconnect()
        }
        wire = nil
        videoPoll?.cancel()
        videoPoll = nil
        audioPlayer = nil
        connectionPath = nil
        sessionStartedAt = nil
        picturePaused = false
        pictureResumeWatchdog?.cancel()
        pictureResumeWatchdog = nil
        previewViewers = 0
        filePreview = nil
        phase = .disconnected
    }

    /// Everything goes through the session's coalescer, so the rules about what may be merged and what must never be dropped live in one place.
    func send(_ command: RemoteCommand) {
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
