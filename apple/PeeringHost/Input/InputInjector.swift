import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore
import os

let inputLog = Logger(subsystem: "pl.dmq.peering.host", category: "input")

/// Posts what the phones send as pointer and keyboard events.
/// Every posting call is gated on Accessibility trust: without it CGEvent.post is a silent no-op, so a client connects and nothing happens.
/// `@unchecked Sendable`: every mutable property is touched only on ``queue``, apart from the copy of the mapping that other threads read.
final class InputInjector: @unchecked Sendable {
    /// The one queue input is decided and posted on, whichever connection it came by. The input gate runs on it too. Nothing on it may wait for the main thread, which waits for this queue at a Stop and a quit.
    let queue = DispatchQueue(label: "pl.dmq.peering.host.input", qos: .userInteractive)

    /// What a pointer position is mapped through, changed mid-session by a source switch or a window moved or resized. See ``transform``.
    private(set) var mapping: InputTransform?
    private let reportedTransform: OSAllocatedUnfairLock<InputTransform?>

    /// Only ever a clamped position, so clicks, drags and scroll-at-cursor can reuse it. The initial zero is read only by a click before any move.
    var cursor: CGPoint = .zero {
        didSet { windowMove?.travel.moved(to: cursor) }
    }

    var glideInProgress: GlideInProgress?
    var pointerPostedAt: DispatchTime?
    var joystick = JoystickMotion()
    /// Told where the pointer ended up once the joystick has been still, since the phone only has an estimate built from the nudges it sent.
    private(set) var onJoystickSettled: (@Sendable (NormalizedPoint) -> Void)?

    // One shared source avoids allocating per event; hidSystemState reads modifier state correctly.
    let eventSource = CGEventSource(stateID: .hidSystemState)
    var hasWarnedUntrusted = false

    var posted = PostedInputState()
    var lastTextPostedAt: ContinuousClock.Instant?

    /// From a mouse-down with command held until the mouse-up, including while the AX lookup runs and after it returns nothing. Whether it was a window move or a click is known only at the mouse-up, from how far the pointer went.
    var windowMove: WindowMove?

    var nextWindowMoveID: UInt64 = 0

    /// Not the input queue: an Accessibility call to an unresponsive application blocks until the API timeout, and every key and click would wait behind it. It holds no state: what it finds goes back to the input queue.
    let windowMoveQueue = DispatchQueue(label: "pl.dmq.peering.host.input.window-move")

    let systemWide = AXUIElementCreateSystemWide()

    /// Bounded because the chain is read from another process a call at a time; a loop would never return.
    static let maximumAncestorDepth = 32

    /// The modifier keys in the order a chord presses them; a chord releases them in reverse.
    /// This is the order a physical keyboard produces, and some applications match on it.
    static let modifierKeys: [(bit: Modifiers, code: UInt16)] = [
        (.control, 59),
        (.option, 58),
        (.shift, 56),
        (.command, 55),
    ]

    private let isTrusted: @Sendable () -> Bool

    /// - Parameter isTrusted: injectable so the refusal path can be exercised. The default
    ///   is the real check; nothing else about this type should be mocked.
    init(
        transform: InputTransform? = nil,
        isTrusted: @escaping @Sendable () -> Bool = { AXIsProcessTrusted() }
    ) {
        mapping = transform
        reportedTransform = OSAllocatedUnfairLock(initialState: transform)
        self.isTrusted = isTrusted
    }

    /// The mapping currently in force, for any thread. It outlives a stopped capture, so a paused window keeps mapping to that window;
    /// while it is `nil` every pointer command is a no-op.
    var transform: InputTransform? {
        get { reportedTransform.withLock { $0 } }
        set {
            // Frames report geometry sixty times a second, nearly always unchanged; only a change goes to the queue.
            let changed = reportedTransform.withLock { reported -> Bool in
                guard reported != newValue else { return false }
                reported = newValue
                return true
            }
            guard changed else { return }
            // The newest one, not the one handed in: two threads report it, and their changes can reach the queue in the other order.
            queue.async { [self] in mapping = reportedTransform.withLock { $0 } }
        }
    }

    /// Where the last event was posted, for a caller on any queue but the input queue.
    func lastPostedLocation() -> CGPoint {
        queue.sync { cursor }
    }

    func reportSettledJoystick(to report: (@Sendable (NormalizedPoint) -> Void)?) {
        queue.async { [self] in onJoystickSettled = report }
    }

    /// Only on ``queue``.
    func perform(_ input: InputCommand) {
        dispatchPrecondition(condition: .onQueue(queue))
        guard isTrusted() else {
            warnUntrustedOnce()
            return
        }

        switch input.event {
        case .pointerMove(let point): movePointer(to: point)
        case .joystickMove(let dx, let dy): nudgePointer(dx: dx, dy: dy)
        case .buttonDown(let button): press(button)
        case .buttonUp(let button): release(button)
        case .scroll(let dx, let dy): scroll(dx: dx, dy: dy)
        case .keyDown(let keyCode, let modifiers):
            if modifiers.contains(.topRowAction), let key = MediaKey(functionKeyCode: keyCode) {
                postMediaKey(key)
            } else {
                postKey(code: keyCode, down: true, modifiers: modifiers.subtracting(.topRowAction))
            }
        case .keyUp(let keyCode, let modifiers):
            if modifiers.contains(.topRowAction), MediaKey(functionKeyCode: keyCode) != nil { break }
            postKey(code: keyCode, down: false, modifiers: modifiers.subtracting(.topRowAction))
        case .text(let text): postText(text)
        }
    }

    // MARK: - Teardown

    /// Releases what the client left held. A client dropping between key down and up leaves the window server believing the modifier is pressed (every later keystroke becomes a shortcut), and a lost mouse-down makes the next physical click complete the client's drag.
    /// Called when the last client goes: held state belongs to the Mac and cannot be attributed to one client, and releasing it under another client would drop a modifier it holds for real.
    /// Deliberately not gated on Accessibility trust: it only undoes events, and while untrusted nothing was ever held.
    /// A window move in progress is dropped too, and the window left where the last move put it. Dropped before the guard because the guard returns when nothing is held, and command can be released first, leaving a grab that would swallow the next session's pointer moves.
    /// Only on ``queue``.
    func releaseAll() {
        dispatchPrecondition(condition: .onQueue(queue))
        windowMove = nil
        dropGlide()
        let held = posted.takeKeysAndButtons()
        let heldModifiers = posted.modifiers
        // Nothing to undo: a flags change with no change, or a mouse-up for a button never pressed, invents input (a real event a view under the cursor acts on).
        guard !held.keys.isEmpty || !held.buttons.isEmpty || !heldModifiers.isEmpty else { return }

        // Keys before their modifiers, as a chord lets go. A plain key left down repeats on the Mac until it is pressed again.
        for code in held.keys {
            postKeyEvent(code: code, down: false)
        }

        // Through transition so each bit is released along a real chord's path, with the resulting state, in reverse press order.
        for (bit, _) in Self.modifierKeys.reversed() {
            transition(bit, down: false)
        }

        for button in held.buttons {
            postMouse(mouseType(for: button, pressed: false), at: cursor, button: cgButton(button))
        }

        inputLog.notice("""
            released input a client left held · \
            \(heldModifiers.rawValue, privacy: .public) modifier bits, \
            \(held.keys.count, privacy: .public) key(s), \
            \(held.buttons.count, privacy: .public) button(s)
            """)
    }
}
