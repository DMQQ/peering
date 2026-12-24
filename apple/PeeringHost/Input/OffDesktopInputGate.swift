import AppKit
import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore
import os

/// Holds input until what it is for is ready: a window on a desktop the Mac is not showing, until the Mac has gone there; keys for the Touch ID dialog, until it has a password field.
final class OffDesktopInputGate: @unchecked Sendable {
    private let lock = NSLock()
    private var held: [RemoteCommand]?
    private let deliver: @Sendable (RemoteCommand) -> Void

    private static let arrivalTimeout: Duration = .milliseconds(1500)
    private static let passwordFieldDelay: Duration = .milliseconds(600)
    private static let raiseSettle: Duration = .milliseconds(150)

    private let raise: @MainActor @Sendable (CaptureSource) -> Void

    init(raise: @escaping @MainActor @Sendable (CaptureSource) -> Void, deliver: @escaping @Sendable (RemoteCommand) -> Void) {
        self.raise = raise
        self.deliver = deliver
    }

    func pass(_ command: RemoteCommand, source: CaptureSource?) {
        let heldBack = lock.withLock { () -> Bool in
            guard held != nil else { return false }
            held?.append(command)
            return true
        }
        guard !heldBack else { return }

        guard command.startsInteraction else {
            deliver(command)
            return
        }
        guard case .window(let windowID)? = source, !Self.isOnScreen(windowID) else {
            if let source, command.needsFocus, Self.isBehindAnotherApp(source) {
                holdWhileRaising(command, source: source)
                return
            }
            holdForTouchIDDialog(command)
            return
        }

        lock.withLock { held = [command] }
        Task.detached { [self] in
            await MainActor.run { _ = switchToSpace(holding: windowID) }
            let clock = ContinuousClock()
            let deadline = clock.now + Self.arrivalTimeout
            while clock.now < deadline, !Self.isOnScreen(windowID) {
                try? await Task.sleep(for: .milliseconds(40))
            }
            flush()
        }
    }

    private func holdWhileRaising(_ command: RemoteCommand, source: CaptureSource) {
        lock.withLock { held = [command] }
        Task.detached { [self] in
            await raise(source)
            try? await Task.sleep(for: Self.raiseSettle)
            flush()
        }
    }

    private static func isBehindAnotherApp(_ source: CaptureSource) -> Bool {
        let front = NSWorkspace.shared.frontmostApplication
        return TypingFocusRule.needsRaise(
            owner: HostModel.owningProcess(of: source),
            frontmost: front?.processIdentifier,
            frontmostIsOrdinaryApp: front?.activationPolicy == .regular
        )
    }

    /// A typed key with the Touch ID dialog up: press its password button first, and hold the keys until the dialog has made its field and taken the keyboard.
    private func holdForTouchIDDialog(_ command: RemoteCommand) {
        guard command.isTyping, let dialog = TouchIDPromptAdvance.pressUsePassword() else {
            deliver(command)
            return
        }
        lock.withLock { held = [command] }
        Task.detached { [self] in
            let clock = ContinuousClock()
            let deadline = clock.now + Self.arrivalTimeout
            try? await Task.sleep(for: Self.passwordFieldDelay)
            while !TouchIDPromptAdvance.hasKeyboard(dialog), clock.now < deadline {
                try? await Task.sleep(for: .milliseconds(100))
            }
            if !TouchIDPromptAdvance.hasKeyboard(dialog) {
                // What was typed is likely a password: sent on, it would land in whichever app has the keyboard.
                inputLog.warning("Touch ID dialog never took the keyboard; dropped the keys typed for it")
                lock.withLock { held?.removeAll(where: \.isKeystroke) }
            }
            flush()
        }
    }

    private func flush() {
        while let next = lock.withLock({ () -> RemoteCommand? in
            guard var queue = held, !queue.isEmpty else {
                held = nil
                return nil
            }
            let first = queue.removeFirst()
            held = queue
            return first
        }) {
            deliver(next)
        }
    }

    private static func isOnScreen(_ windowID: CGWindowID) -> Bool {
        guard let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]]
        else { return false }
        return info.first?[kCGWindowIsOnscreen as String] as? Bool ?? false
    }
}

private extension RemoteCommand {
    /// Input that means to act on the window. A pointer moving over it does not, so looking around
    /// a window on another desktop leaves the Mac where it is.
    var isTyping: Bool {
        switch self {
        case .keyDown, .textInput: return true
        default: return false
        }
    }

    /// Not scrolling, which goes to whatever is under the pointer wherever the keyboard is.
    var needsFocus: Bool {
        switch self {
        case .mouseDown, .keyDown, .textInput: return true
        default: return false
        }
    }

    var startsInteraction: Bool {
        switch self {
        case .mouseDown, .scroll, .keyDown, .textInput: return true
        default: return false
        }
    }
}
