import Foundation

/// Why the Mac's screen cannot be seen though the stream is healthy: a locked Mac, a display that went away, a display asleep. Each sends the same black frames, so only the Mac can say which.
public enum ScreenNotice: Sendable, CaseIterable, Equatable {
    case locked
    case displayDisconnected
    case asleep

    /// What the Mac knows about the display it is capturing.
    public enum DisplayState: Sendable, Equatable {
        case offline
        case online(awake: Bool)
    }

    /// Locked wins, since locking often sleeps the display too and the lock is what the user must act on. A display's state matters only while a display is captured: a window renders whatever the panel does.
    public static func current(isLocked: Bool, capturedDisplay: DisplayState?) -> ScreenNotice? {
        if isLocked { return .locked }
        switch capturedDisplay {
        case .offline: return .displayDisconnected
        case .online(awake: false): return .asleep
        case .online(awake: true), nil: return nil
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
        }
    }

    /// The English sent on the wire. A phone from before notice codes matches on it, so it must not change.
    public var wireMessage: String {
        switch self {
        case .locked: "This Mac is locked."
        case .displayDisconnected: "That display is no longer connected. Choose another from Sources."
        case .asleep: "This Mac's screen is asleep."
        }
    }

    public var symbol: String {
        switch self {
        case .locked: "lock.fill"
        case .displayDisconnected: "display.slash"
        case .asleep: "moon.zzz.fill"
        }
    }

    /// - Parameter lockedDisplayID: the display the phone's unlock sheet should show; used only by ``locked``.
    public func payload(lockedDisplayID: UInt32?) -> NoticePayload {
        NoticePayload(
            message: wireMessage,
            symbol: symbol,
            lockedDisplayID: self == .locked ? lockedDisplayID : nil,
            code: code.rawValue
        )
    }
}
