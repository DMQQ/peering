import Foundation

/// Why the Mac's screen cannot be seen though the stream is healthy: a locked Mac, a display that went away, a display asleep. Each sends the same black frames, so only the Mac can say which.
public enum ScreenNotice: Sendable, CaseIterable, Equatable {
    case locked
    case displayDisconnected
    case asleep
    case promptOutsidePicture

    /// What the Mac knows about the display it is capturing.
    public enum DisplayState: Sendable, Equatable {
        case offline
        case online(awake: Bool)
    }

    /// Locked wins, since locking often sleeps the display too and the lock is what the user must act on. A display's state matters only while a display is captured: a window renders whatever the panel does. A system prompt is said only without a display: a display's picture already shows it.
    public static func current(isLocked: Bool, capturedDisplay: DisplayState?, promptOutsidePicture: Bool = false) -> ScreenNotice? {
        if isLocked { return .locked }
        switch capturedDisplay {
        case .offline: return .displayDisconnected
        case .online(awake: false): return .asleep
        case .online(awake: true): return nil
        case nil: return promptOutsidePicture ? .promptOutsidePicture : nil
        }
    }

    public init?(code: NoticeCode) {
        guard let notice = Self.allCases.first(where: { $0.code == code }) else { return nil }
        self = notice
    }

    public var code: NoticeCode {
        switch self {
        case .locked: .screenLocked
        case .displayDisconnected: .displayDisconnected
        case .asleep: .screenAsleep
        case .promptOutsidePicture: .promptOutsidePicture
        }
    }

    /// The English sent on the wire. A phone from before notice codes matches on it, so it must not change.
    public var wireMessage: String {
        switch self {
        case .locked: "This Mac is locked."
        case .displayDisconnected: "That display is no longer connected. Choose another from Sources."
        case .asleep: "This Mac's screen is asleep."
        case .promptOutsidePicture: "This Mac is asking for a password in a window this picture does not show. Choose the whole screen from Sources."
        }
    }

    public var symbol: String {
        switch self {
        case .locked: "lock.fill"
        case .displayDisconnected: "display.slash"
        case .asleep: "moon.zzz.fill"
        case .promptOutsidePicture: "key.fill"
        }
    }

    /// - Parameters:
    ///   - lockedDisplayID: the display the phone's unlock sheet should show; used only by ``locked``. Never sent with another notice: the phone reads it as "the Mac is locked".
    ///   - promptDisplayID: the display the prompt is on; used only by ``promptOutsidePicture``.
    ///   - promptText: what the prompt says; used only by ``promptOutsidePicture``.
    public func payload(lockedDisplayID: UInt32?, promptDisplayID: UInt32? = nil, promptText: String? = nil) -> NoticePayload {
        NoticePayload(
            message: wireMessage,
            symbol: symbol,
            lockedDisplayID: self == .locked ? lockedDisplayID : nil,
            code: code.rawValue,
            promptDisplayID: self == .promptOutsidePicture ? promptDisplayID : nil,
            promptText: self == .promptOutsidePicture ? promptText : nil
        )
    }
}
