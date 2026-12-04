import Foundation

/// The body of ``MessageKind/clientState``.
public struct ClientStatePayload: Codable, Sendable, Equatable {
    public var background: Bool

    public init(background: Bool) {
        self.background = background
    }
}

/// What the app last asked the Mac to be told, and what the Mac has been told, so a notice that could not go yet goes when it can.
struct ClientStateNotice: Equatable {
    private(set) var wanted = false
    private(set) var sent = false

    mutating func want(_ background: Bool) {
        wanted = background
    }

    /// - Returns: the state to send now, or nil when the Mac already has it, is not ready, or is not ready.
    mutating func takePending(isReady: Bool) -> Bool? {
        guard isReady, sent != wanted else { return nil }
        sent = wanted
        return wanted
    }

    /// A new session knows nothing of what an earlier one was told.
    mutating func startOver() {
        sent = false
    }
}

/// How long the host lets a session stay silent before ending it.
public enum SessionSilenceLimits {
    public static let authorized: TimeInterval = 60
    public static let handshake: TimeInterval = 30
    public static let approval: TimeInterval = 120
    /// A frozen phone sends nothing at all, so a session that said it left the foreground gets longer than a live one. One that never returns is still reaped.
    public static let backgrounded: TimeInterval = 180

    /// A foreground phone on a relay pings every second and gives up itself after six, so this much silence from one is a session the relay ended without a word (a spent allowance drops the routes with no close message) or a lost network. Waiting the full minute left the Mac looking connected to nobody.
    public static let relayedForeground: TimeInterval = 12

    public static func limit(isAuthorized: Bool, clientInBackground: Bool, viaRelay: Bool = false) -> TimeInterval {
        guard isAuthorized else { return handshake }
        if clientInBackground { return backgrounded }
        return viaRelay ? relayedForeground : authorized
    }
}

/// Per-session state on the host: whether the client said it left the foreground, and whether the picture should run as a result.
public struct ClientPictureState: Sendable, Equatable {
    public enum Action: Sendable, Equatable {
        case none
        case pauseVideo
        case resumeVideo
    }

    public private(set) var inBackground = false
    private var userPausedPicture = false

    public init() {}

    /// A repeat of the current state does nothing, and a client that paused the picture itself keeps it paused when it comes back.
    public mutating func clientBackground(_ background: Bool) -> Action {
        guard background != inBackground else { return .none }
        inBackground = background
        guard !userPausedPicture else { return .none }
        return background ? .pauseVideo : .resumeVideo
    }

    /// The client's own `setVideoEnabled`. While it is in the background a resume is held back until it returns.
    public mutating func pictureRequested(_ enabled: Bool) -> Action {
        userPausedPicture = !enabled
        guard !inBackground else { return .none }
        return enabled ? .resumeVideo : .pauseVideo
    }
}
