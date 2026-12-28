import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore
import os

/// A window under a command press, and where it stood then.
/// `@unchecked Sendable`: neither field changes, and an Accessibility element may be used from any thread.
private struct GrabbedWindow: @unchecked Sendable {
    let element: AXUIElement
    /// The window is positioned, not displaced (no delta form), so offsets are added to this.
    let origin: CGPoint
}

extension InputInjector {
    struct WindowMove {
        /// Tells grabs apart: what the window-move queue answers late must not land on the next drag.
        let id: UInt64
        /// Begins at the pointer position of the grab, in cursor space. Offsets are measured from it.
        var travel: PressTravel
        /// nil before the lookup lands, and for good when it came back empty.
        fileprivate var window: GrabbedWindow?
        /// One position change at a time: an application slower than the pointer is sent the newest position next, not every one it missed.
        var isChangingPosition = false
        /// A refused position change is refused sixty times a second; log one line.
        var hasReportedFailure = false

        init(id: UInt64, from pointer: CGPoint) {
            self.id = id
            travel = PressTravel(from: pointer)
        }
    }

    /// The Move button exists because command-drag does not work: the modifier is genuinely held and the window still does not move. So the window is moved by the AX position API, every step checked.
    /// A drag that finds no window does nothing at all. A press that never becomes a drag is a click, whatever was found: see ``postCommandClick(at:)``.
    func beginWindowMove() {
        nextWindowMoveID += 1
        let id = nextWindowMoveID
        // Placed by the pointer at press, not the one when the lookup returns.
        let grab = cursor
        windowMove = WindowMove(id: id, from: grab)
        windowMoveQueue.async { [weak self] in
            guard let self, let window = grabWindow(at: grab) else { return }
            queue.async { [self] in
                guard windowMove?.id == id else { return }
                windowMove?.window = window
                carryWindowToPointer()
            }
        }
    }

    /// On the window-move queue.
    private func grabWindow(at grab: CGPoint) -> GrabbedWindow? {
        guard let window = windowElement(at: grab) else {
            // Nothing under the pointer: the grab stays armed until the button comes up and moves nothing, so the command-drag is inert.
            inputLog.notice("""
                no window under \(grab.x, privacy: .public),\(grab.y, privacy: .public), so \
                this command-drag moves nothing
                """)
            return nil
        }

        guard let origin = pointValue(kAXPositionAttribute, of: window) else {
            inputLog.notice("the window under the pointer reports no position, so it cannot be moved")
            return nil
        }

        // Asked once before the drag: an unsettable window fails every move, so one question beats sixty silent failures a second. Only a definite no stops the grab; a timed-out check is not a refusal.
        var settable: DarwinBoolean = false
        let check = AXUIElementIsAttributeSettable(window, kAXPositionAttribute as CFString, &settable)
        if check == .success, !settable.boolValue {
            inputLog.error("the window under the pointer refuses a position change, so it will not move")
            return nil
        }
        return GrabbedWindow(element: window, origin: origin)
    }

    /// Only once the press is a drag: a click with a tremor in it must not nudge the window first.
    /// Measured from the grab each time, not accumulated, so a delayed, skipped or refused move leaves nothing behind.
    func carryWindowToPointer() {
        guard let move = windowMove, move.travel.isDrag, !move.isChangingPosition, let window = move.window else { return }
        windowMove?.isChangingPosition = true
        let pointer = cursor
        let target = CGPoint(
            x: window.origin.x + (pointer.x - move.travel.origin.x),
            y: window.origin.y + (pointer.y - move.travel.origin.y)
        )
        windowMoveQueue.async { [weak self] in
            let error = Self.place(window, at: target)
            self?.queue.async { [weak self] in self?.windowPlaced(for: pointer, error: error, id: move.id) }
        }
    }

    private static func place(_ window: GrabbedWindow, at target: CGPoint) -> AXError {
        // A bare CGPoint in the space cursor is in. Verified: kAXPositionAttribute is points with 0,0 at the top-left of the menu bar screen, y down, matching CGWindowListCopyWindowInfo (a window at y 33 read 33, and y + 90 moved it down 90); a window would otherwise jump a display height from the pointer.
        var target = target
        guard let value = AXValueCreate(.cgPoint, &target) else { return .failure }
        return AXUIElementSetAttributeValue(window.element, kAXPositionAttribute as CFString, value)
    }

    private func windowPlaced(for pointer: CGPoint, error: AXError, id: UInt64) {
        guard let move = windowMove, move.id == id else { return }
        windowMove?.isChangingPosition = false
        // Once per grab: sixty identical lines a second would bury the log.
        if error != .success, !move.hasReportedFailure {
            windowMove?.hasReportedFailure = true
            inputLog.error("""
                a window move was refused with \(error.rawValue, privacy: .public), so the window \
                is not following the pointer
                """)
        }
        if cursor != pointer { carryWindowToPointer() }
    }

    /// How far the press that ended went, nil when there was no grab.
    func endWindowMove() -> PressTravel? {
        defer { windowMove = nil }
        return windowMove?.travel
    }

    /// The click a command press turned out to be. Command is added because it may have been let go while the button was down.
    func postCommandClick(at location: CGPoint) {
        postMouse(.leftMouseDown, at: location, button: .left, adding: .command)
        postMouse(.leftMouseUp, at: location, button: .left, adding: .command)
    }

    private func windowElement(at point: CGPoint) -> AXUIElement? {
        // Window list before the hit test, which fixes a crash: a hit test over one of our own windows is served in-process on this queue and runs AppKit and SwiftUI accessibility off the main thread, tripping SwiftUI's main-thread assertion. The pid check below runs too late. A window list is Core Graphics and safe anywhere.
        if OwnWindows.contains(point) { return nil }

        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(
            systemWide, Float(point.x), Float(point.y), &hit
        ) == .success, let hit else { return nil }

        // Kept as well as the check above: this reads the element the system resolved, covering an owner that changed between the calls.
        var pid: pid_t = 0
        if AXUIElementGetPid(hit, &pid) == .success, pid == getpid() { return nil }

        // A hit lands on whatever is drawn there, so the element to move is an ancestor: kAXWindowAttribute first, then the walk below for elements with no window (the menu bar answers no value, correctly).
        if let window = elementValue(kAXWindowAttribute, of: hit) { return window }

        var node: AXUIElement? = hit
        var depth = 0
        while let current = node, depth < Self.maximumAncestorDepth {
            if stringValue(kAXRoleAttribute, of: current) == kAXWindowRole { return current }
            node = elementValue(kAXParentAttribute, of: current)
            depth += 1
        }
        return nil
    }

    /// nil when the element does not answer with a CGPoint (gone since the hit test, or the wrong type); AXValueGetValue makes the wrong type a nil rather than a trap.
    private func pointValue(_ attribute: String, of element: AXUIElement) -> CGPoint? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success,
              let ref, CFGetTypeID(ref) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        guard AXValueGetValue(ref as! AXValue, .cgPoint, &point) else { return nil }
        return point
    }

    private func elementValue(_ attribute: String, of element: AXUIElement) -> AXUIElement? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success,
              let ref, CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(ref, to: AXUIElement.self)
    }

    private func stringValue(_ attribute: String, of element: AXUIElement) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success,
              let ref, CFGetTypeID(ref) == CFStringGetTypeID() else { return nil }
        return ref as? String
    }
}
