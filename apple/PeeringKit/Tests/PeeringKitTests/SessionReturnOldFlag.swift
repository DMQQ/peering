import RemoteCore

/// The flag the app kept for a return from the background, written down as it was set and cleared, to hold the lifecycle's own answer against.
struct SessionReturnOldFlag: Equatable {
    private(set) var isSet = false

    /// `SessionModel.enteringForeground()`, read from the session on screen before any Mac was dialled.
    mutating func appCameToFront(phase: ClientSession.Phase, userEndedDeliberately: Bool) {
        isSet = phase != .ready && !userEndedDeliberately
    }

    /// `SessionSurface.updateSessionCover()`, once the cover had read the flag: the return was over when the session was ready or nothing was coming back.
    mutating func screenLooked(phase: ClientSession.Phase, isBeingPutBack: Bool, isDialling: Bool) {
        if isSet, phase == .ready || !(phase.holdsSession || isBeingPutBack || isDialling) { isSet = false }
    }
}
