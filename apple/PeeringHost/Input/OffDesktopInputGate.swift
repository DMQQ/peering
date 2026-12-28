import AppKit
import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore
import os

/// Holds input until what it is for is ready: a window on a desktop the Mac is not showing, until the Mac has gone there; keys for the Touch ID dialog, until it has a password field. One per server, and shut for good when that server stops or the app quits.
///
/// `@unchecked Sendable`: every mutable property is touched only on `queue`, the injector's, where what passes is posted too. So a command is decided on and posted in one turn, in the order it arrived, and nothing is posted after a stop.
final class OffDesktopInputGate: @unchecked Sendable {
    private typealias Hold = ServerInputGate<InputCommand>.Hold

    private let queue: DispatchQueue
    private var gate = ServerInputGate<InputCommand>()
    /// A click or key reaches the Mac on both the control connection and the direct path; the first copy is let through.
    private var duplicates = DuplicateInputFilter()
    /// Input arriving while a mosaic is shown comes sixty times a second, so it is counted and said once at the start and then once every ten seconds.
    private var mosaicDrops = LogTally(every: .seconds(10))
    private let touchIDDialog: TouchIDDialogWatch
    private let raise: @MainActor @Sendable (CaptureSource) async -> Void
    private let deliver: @Sendable (InputCommand) -> Void

    private static let arrivalTimeout: Duration = .milliseconds(1500)
    private static let passwordFieldDelay: Duration = .milliseconds(600)
    private static let raiseSettle: Duration = .milliseconds(150)

    /// - Parameter deliver: called on `queue`.
    init(
        queue: DispatchQueue,
        raise: @escaping @MainActor @Sendable (CaptureSource) async -> Void,
        deliver: @escaping @Sendable (InputCommand) -> Void
    ) {
        self.queue = queue
        self.raise = raise
        self.deliver = deliver
        touchIDDialog = TouchIDDialogWatch(queue: queue)
    }

    /// For a client that has gone: what was held is dropped and a hold still waiting delivers nothing. Without it a key held for a desktop switch was pressed after the release, with no key-up to follow.
    /// Only on `queue`, in the same turn as the release.
    func clientsLeft() {
        dispatchPrecondition(condition: .onQueue(queue))
        gate.clientsLeft()
    }

    /// For a server that has stopped or whose app is quitting, before what the phones held is released: its sessions go on sending for a moment, and a key they pressed after the release stayed down with nothing left to let it go.
    /// Only on `queue`, in the same turn as the release.
    func stop() {
        dispatchPrecondition(condition: .onQueue(queue))
        gate.serverStopped()
        touchIDDialog.stop()
    }

    /// From the queue of the connection the command came by.
    /// - Parameter source: what the phone was shown when it arrived.
    func receive(_ command: InputCommand, from path: DuplicateInputFilter.Source, showing source: CaptureSource?) {
        queue.async { [self] in
            guard duplicates.shouldApply(command.command, from: path, now: ProcessInfo.processInfo.systemUptime) else { return }
            // A mosaic takes no input (a point's meaning depends on the tile); a backstop against a stale single-source transform.
            if source?.isMosaic == true { return noteDroppedForMosaic(command) }
            guard gate.arrive(command) == .free else { return }
            pass(command, showing: source)
        }
    }

    private func pass(_ command: InputCommand, showing source: CaptureSource?) {
        let verdict = InputGateVerdict(
            for: command.kind, from: source,
            windowIsOnScreen: Self.isOnScreen,
            isBehindAnotherApp: Self.isBehindAnotherApp,
            unadvancedTouchIDDialog: touchIDDialog.dialogForTyping
        )
        switch verdict {
        case .pass: deliver(command)
        case .holdUntilOnDesktop(let windowID): holdUntilOnDesktop(command, windowID: windowID)
        case .holdWhileRaising(let source): holdWhileRaising(command, source: source)
        case .holdForTouchIDDialog(let dialog): holdForPasswordField(command, of: dialog)
        }
    }

    private func noteDroppedForMosaic(_ command: InputCommand) {
        guard let counted = mosaicDrops.note("\(command.kind)") else { return }
        inputLog.notice("input dropped, a mosaic is on screen: \(counted, privacy: .public)")
    }

    /// Holds `command` and all that arrives after it until `ready` returns, then delivers them in order.
    /// One line a hold and one for its release in ``flush(_:)``, never one an event: a tap that did nothing can then be read as held, and for what.
    private func hold(_ command: InputCommand, until awaited: String, ready: @escaping @Sendable (Hold) async -> Void) {
        guard let hold = gate.beginHold(with: command) else { return }
        inputLog.notice("input held until \(awaited, privacy: .public)")
        Task.detached { [self] in
            await ready(hold)
            queue.async { [self] in flush(hold) }
        }
    }

    private func holdUntilOnDesktop(_ command: InputCommand, windowID: CGWindowID) {
        hold(command, until: "the Mac is on the desktop of window:\(windowID)") { _ in
            await MainActor.run { _ = switchToSpace(holding: windowID) }
            let clock = ContinuousClock()
            let deadline = clock.now + Self.arrivalTimeout
            while clock.now < deadline, !Self.isOnScreen(windowID) {
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }

    private func holdWhileRaising(_ command: InputCommand, source: CaptureSource) {
        hold(command, until: "\(source.stableID) is in front") { [raise] _ in
            await raise(source)
            try? await Task.sleep(for: Self.raiseSettle)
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
    private func holdForPasswordField(_ command: InputCommand, of dialog: TouchIDDialog) {
        touchIDDialog.advancing(dialog)
        hold(command, until: "the Touch ID dialog has its password field") { [self] hold in
            // With no password button to press the keys go where they would have gone.
            guard TouchIDPromptAdvance.pressUsePassword(of: dialog) else { return }
            let clock = ContinuousClock()
            let deadline = clock.now + Self.arrivalTimeout
            try? await Task.sleep(for: Self.passwordFieldDelay)
            while !TouchIDPromptAdvance.hasKeyboard(dialog) {
                guard clock.now < deadline else { return dropKeys(of: hold) }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// What was typed is likely a password: sent on, it would land in whichever app has the keyboard.
    private func dropKeys(of hold: Hold) {
        inputLog.warning("Touch ID dialog never took the keyboard; dropped the keys typed for it")
        queue.async { [self] in gate.removeAll(of: hold, where: \.command.isKeystroke) }
    }

    private func flush(_ hold: Hold) {
        var delivered = 0
        while let next = gate.next(of: hold) {
            deliver(next)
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
