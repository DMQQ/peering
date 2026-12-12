import Foundation
import RemoteCore

extension MacSession {
    /// The person's Retry: skips whatever the reconnect ladder is waiting for. A dial already in flight is left to finish.
    func retryNow() {
        if phase == .ready {
            logEvent("Retry pressed, asking for the picture again")
            wire?.retryVideoAfterNetworkChange()
            send(.setVideoEnabled(true))
            send(.requestKeyframe)
            return
        }
        logEvent("Retry pressed, dialling now")
        reconnectTask?.cancel()
        reconnectTask = nil
        hasGivenUpResuming = false
        resumeIfNeeded()
    }
}
