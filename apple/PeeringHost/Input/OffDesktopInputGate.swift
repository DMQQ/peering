import AppKit
import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore
import os

/// Holds input until what it is for is ready: a window on a desktop the Mac is not showing, until the Mac has gone there; keys for the Touch ID dialog, until it has a password field. One per server, and shut for good when that server stops or the app quits.
final class OffDesktopInputGate: @unchecked Sendable {
    private typealias Hold = ServerInputGate<InputCommand>.Hold

    private let lock = NSLock()
    /// Guarded by `lock`.
    private var gate = ServerInputGate<InputCommand>()
    private let deliver: @Sendable (InputCommand) -> Void
    private let releaseLeftHeld: @Sendable () -> Void

    private static let arrivalTimeout: Duration = .milliseconds(1500)
    private static let passwordFieldDelay: Duration = .milliseconds(600)
    private static let raiseSettle: Duration = .milliseconds(150)

    private let raise: @MainActor @Sendable (CaptureSource) -> Void

    /// `releaseLeftHeld` lets go of everything the phones hold down. It is run here only for a delivery the stop overtook, see ``send(_:)``.
    init(
        raise: @escaping @MainActor @Sendable (CaptureSource) -> Void,
        deliver: @escaping @Sendable (InputCommand) -> Void,
        releaseLeftHeld: @escaping @Sendable () -> Void
    ) {
        self.raise = raise
        self.deliver = deliver
        self.releaseLeftHeld = releaseLeftHeld
    }

    /// For a client that has gone: what was held is dropped and a hold still waiting delivers nothing. Without it a key held for a desktop switch was pressed after the release, with no key-up to follow.
    func reset() {
        lock.withLock { gate.clientsLeft() }
    }

    /// For a server that has stopped or whose app is quitting, before what the phones held is released: its sessions go on sending for a moment, and a key they pressed after the release stayed down with nothing left to let it go.
    func stop() {
        lock.withLock { gate.serverStopped() }
    }

    func pass(_ command: InputCommand, source: CaptureSource?) {
        guard lock.withLock({ gate.arrive(command) }) == .free else { return }

        guard command.kind.startsInteraction else {
            send(command)
            return
        }
        guard case .window(let windowID)? = source, !Self.isOnScreen(windowID) else {
            if let source, command.kind.needsFocus, Self.isBehindAnotherApp(source) {
                holdWhileRaising(command, source: source)
                return
            }
            holdForTouchIDDialog(command)
            return
        }

        guard let hold = beginHold(with: command, until: "the Mac is on the desktop of window:\(windowID)") else { return }
        Task.detached { [self] in
            await MainActor.run { _ = switchToSpace(holding: windowID) }
            let clock = ContinuousClock()
            let deadline = clock.now + Self.arrivalTimeout
            while clock.now < deadline, !Self.isOnScreen(windowID) {
                try? await Task.sleep(for: .milliseconds(40))
            }
            flush(hold)
        }
    }

    /// Nil when the other input path began a hold since this command was looked at, which it has then joined, and when the server has stopped.
    /// One line a hold and one for its release in ``flush(_:)``, never one an event: a tap that did nothing can then be read as held, and for what.
    private func beginHold(with command: InputCommand, until awaited: String) -> Hold? {
        let hold = lock.withLock { gate.beginHold(with: command) }
        if hold != nil { inputLog.notice("input held until \(awaited, privacy: .public)") }
        return hold
    }

    /// The stop can land between the gate's yes and the injector, on another thread, and what is pressed then is pressed after the stop's release. The gate says when that happened, and the release runs again.
    private func send(_ command: InputCommand) {
        guard lock.withLock({ gate.beginDelivery() }) else { return }
        deliver(command)
        finishDelivery()
    }

    private func finishDelivery() {
        if lock.withLock({ gate.endDelivery() }) { releaseLeftHeld() }
    }

    private func holdWhileRaising(_ command: InputCommand, source: CaptureSource) {
        guard let hold = beginHold(with: command, until: "\(source.stableID) is in front") else { return }
        Task.detached { [self] in
            await raise(source)
            try? await Task.sleep(for: Self.raiseSettle)
            flush(hold)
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
    private func holdForTouchIDDialog(_ command: InputCommand) {
        guard command.kind.isTyping, let dialog = TouchIDPromptAdvance.pressUsePassword() else {
            send(command)
            return
        }
        guard let hold = beginHold(with: command, until: "the Touch ID dialog has its password field") else { return }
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
                lock.withLock { gate.removeAll(of: hold, where: \.command.isKeystroke) }
            }
            flush(hold)
        }
    }

    private func flush(_ hold: Hold) {
        var delivered = 0
        while let next = lock.withLock({ gate.next(of: hold) }) {
            deliver(next)
            finishDelivery()
            delivered += 1
        }
        // None delivered is a hold its client or its server ended, or one whose keys were all taken back.
        inputLog.notice("held input released: \(delivered, privacy: .public) event(s) delivered")
    }

    private static func isOnScreen(_ windowID: CGWindowID) -> Bool {
        guard let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]]
        else { return false }
        return info.first?[kCGWindowIsOnscreen as String] as? Bool ?? false
    }
}
