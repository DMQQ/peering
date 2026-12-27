import Foundation
import RemoteCore

/// What a session's flags let the app do on its own, where one flag alone gave the wrong answer.
extension SessionResume {
    /// Whether the app may dial this Mac again by itself. `hasBeenReady` outlives the person closing the session and the Mac saying it is stopping, so alone it redialled a closed Mac at the next Bonjour update.
    public static func mayRedial(hasBeenReady: Bool, isReconnecting: Bool, userEndedDeliberately: Bool) -> Bool {
        !userEndedDeliberately && (hasBeenReady || isReconnecting)
    }

    /// A failure found while a session the person closed was still saying goodbye, which is nobody's to read. One that follows a Mac saying it is stopping is not this: that session is marked ended while its phase has yet to leave.
    public static func isFailureAfterPersonEnded(
        _ reported: ClientSession.Phase, userEndedDeliberately: Bool, shown: ClientSession.Phase
    ) -> Bool {
        guard case .failed = reported else { return false }
        return userEndedDeliberately && shown == .disconnected
    }

    /// Whether a failure no redial can fix (``isTerminal(_:)``) also takes the restore at launch with it. Not for a connection the person opened, which says nothing about the Mac before it, and not while another Mac is open: the request is one for the whole app, and without it that Mac's next drop is not put back.
    public static func forgetsRestoreAfterTerminalFailure(hasBeenReady: Bool, isComingBack: Bool, anotherMacIsOpen: Bool) -> Bool {
        (hasBeenReady || isComingBack) && !anotherMacIsOpen
    }

    /// Whether a session's word on the restore at launch is written. The request is one for the whole app, so a Mac that will not be dialled again does not take it from another that is still open.
    public static func writesRestoreAtLaunch(_ restores: Bool, anotherMacIsOpen: Bool) -> Bool {
        restores || !anotherMacIsOpen
    }

    /// Whether a give-up belongs to the comeback watch already running and so keeps its stamp. Measured back to when the run that just failed began: judged at the failure, a watch dial that began inside the window and failed after it opened a fresh one, and the watch never ended.
    public static func keepsComebackStamp(secondsSinceGaveUp: TimeInterval?, secondsThisRunTook: TimeInterval, window: TimeInterval) -> Bool {
        guard let secondsSinceGaveUp else { return false }
        return secondsSinceGaveUp - secondsThisRunTook < window
    }
}
