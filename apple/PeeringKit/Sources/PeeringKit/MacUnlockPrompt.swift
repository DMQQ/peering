import Foundation
import RemoteCore

/// Decides when the Unlock sheet appears: once per lock, whether the person closes it or not, and again only after the Mac has been seen unlocked.
public struct MacUnlockGate: Equatable, Sendable {
    private var shownForThisLock = false
    private var shownForThisPrompt = false

    public init() {}

    /// Called with every notice the Mac sends, `nil` included. True when the sheet should appear now.
    public mutating func observe(_ notice: NoticePayload?) -> Bool {
        guard Self.isLocked(notice) else {
            shownForThisLock = false
            return false
        }
        guard !shownForThisLock else { return false }
        shownForThisLock = true
        return true
    }

    /// The same rule for a password window: once per prompt, and again for the next one after the Mac has stopped asking.
    public mutating func observePrompt(_ notice: NoticePayload?) -> Bool {
        guard Self.isAskingForPassword(notice) else {
            shownForThisPrompt = false
            return false
        }
        guard !shownForThisPrompt else { return false }
        shownForThisPrompt = true
        return true
    }

    /// An explicit ask (the `peering://unlock` link) shows the sheet again even if it was closed, but only while the Mac is locked: typing a password into an unlocked Mac would put it in whatever window has focus.
    public mutating func request(_ notice: NoticePayload?) -> Bool {
        guard Self.isLocked(notice) else { return false }
        shownForThisLock = true
        return true
    }

    /// A password window the picture does not show. Only the Mac's own notice says so: the phone cannot tell a prompt from any other window.
    public static func isAskingForPassword(_ notice: NoticePayload?) -> Bool {
        notice?.knownCode == .promptOutsidePicture
    }

    /// A Mac built before notice codes names only the locked display.
    public static func isLocked(_ notice: NoticePayload?) -> Bool {
        guard let notice else { return false }
        return notice.knownCode == .screenLocked || notice.lockedDisplayID != nil
    }
}

/// Why the password sheet is up: the Mac's lock screen, or a window on an unlocked Mac asking for the password (an admin prompt, a keychain unlock).
public enum MacPasswordPurpose: Equatable, Sendable {
    case unlock
    case authorize
}

public enum MacBiometry: Equatable, Sendable {
    case faceID
    case touchID
    case opticID
    case none
}

/// What the sheet says, decided without SwiftUI.
public enum MacUnlockCopy {
    public enum Primary: Equatable, Sendable {
        /// No password saved yet: the primary button opens the password field.
        case enterPassword
        case continueWith(MacBiometry)
    }

    public static func primary(hasSavedPassword: Bool, biometry: MacBiometry) -> Primary {
        guard hasSavedPassword, biometry != .none else { return .enterPassword }
        return .continueWith(biometry)
    }

    public enum Route: Equatable, Sendable {
        case sameNetwork
        case relay
    }

    public static func route(for path: ConnectionPath?) -> Route {
        path == .relay ? .relay : .sameNetwork
    }
}

/// The keystrokes that type a password on the lock screen.
public enum MacUnlockKeystrokes {
    /// Shift, sent first and alone, wakes a sleeping display without typing a character.
    public static let wake: [RemoteCommand] = [
        .keyDown(keyCode: 56, modifiers: []),
        .keyUp(keyCode: 56, modifiers: []),
    ]

    /// Physical keys where the layout has one, as the keycode keyboard sends them; text injection for the rest. Ends with Return.
    public static func typing(
        _ password: String,
        keycode: (Character) -> (code: UInt16, needsShift: Bool)?
    ) -> [RemoteCommand] {
        var commands: [RemoteCommand] = []
        for character in password {
            guard let key = keycode(character) else {
                commands.append(.textInput(String(character)))
                continue
            }
            let modifiers: Modifiers = key.needsShift ? .shift : []
            commands.append(.keyDown(keyCode: key.code, modifiers: modifiers))
            commands.append(.keyUp(keyCode: key.code, modifiers: modifiers))
        }
        commands.append(.keyDown(keyCode: 36, modifiers: []))
        commands.append(.keyUp(keyCode: 36, modifiers: []))
        return commands
    }
}
