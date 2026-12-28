import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore
import os

/// What the pointer commands do. All of it on the injector's queue.
extension InputInjector {
    /// The nudges of a joystick on their way to being posted.
    struct JoystickMotion {
        /// When the last nudge arrived: separates the first nudge of a gesture from the rest.
        var lastNudgeAt: DispatchTime?
        var lastPostedAt: DispatchTime?
        var pendingDx: Double = 0
        var pendingDy: Double = 0
        var settleReport: DispatchWorkItem?

        var hasPending: Bool { pendingDx != 0 || pendingDy != 0 }

        mutating func takePending() -> CGVector {
            defer { (pendingDx, pendingDy) = (0, 0) }
            return CGVector(dx: pendingDx, dy: pendingDy)
        }
    }

    private static let joystickResyncGap: UInt64 = 250_000_000
    /// Nanoseconds between posted mouseMoved events (about 83 Hz): a burst guard sitting below the client's 60 Hz interval (16.7 ms), since a threshold at the interval makes jitter alternate small and double steps.
    private static let joystickPostInterval: UInt64 = 12_000_000
    private static let joystickSettleDelay: TimeInterval = 0.3

    func movePointer(to point: NormalizedPoint) {
        guard let location = location(for: point) else { return }
        // Recorded even when a window is being moved: the next click, drag or scroll posts here, and leaving it at the grab would land the first click where the window used to be.
        cursor = location
        // Posted and the window carried too: the window position is computed from cursor, not from what was posted, so both move by the same delta. Swallowing the move left the drawn pointer parked at the grab while the window slid away, since the phone draws it from the live cursor.
        let held = posted.newestButton
        postMouse(moveType(holding: held), at: location, button: cgButton(held ?? .left))
        carryWindowToPointer()
    }

    func press(_ button: MouseButton) {
        // A press with command held is a window move (the Move button latches the command bit) or a command-click, and only the mouse-up knows which. Armed at press and kept even if command is released. Nothing is posted and no button recorded held until then.
        if button == .left, posted.modifiers.contains(.command) {
            beginWindowMove()
        } else {
            posted.press(button)
            // The last posted position, not the live cursor: a click must land where the user is looking, which is the drawn position.
            postMouse(mouseType(for: button, pressed: true), at: cursor, button: cgButton(button))
        }
    }

    func release(_ button: MouseButton) {
        let wasHeld = posted.release(button)
        if button == .left, let travel = endWindowMove() {
            // A window move posts nothing: no mouse-down went out, so a release would be one with no press. A press that stayed put was a command-click, sent whole now.
            if !travel.isDrag { postCommandClick(at: cursor) }
            return
        }
        // A mouse-up that arrives after releaseAll() has already let the button go is a release with no press, which a view under the pointer acts on.
        guard wasHeld else { return }
        postMouse(mouseType(for: button, pressed: false), at: cursor, button: cgButton(button))
    }

    func scroll(dx: Double, dy: Double) {
        // Vertical is wheel1, horizontal wheel2. The sign is flipped here: the client delta is positive-downward while the wheel reads positive toward the end of the document.
        guard let event = CGEvent(
            scrollWheelEvent2Source: nil,
            units: .pixel,
            wheelCount: 2,
            wheel1: InputEncoding.wheelValue(-dy),
            wheel2: InputEncoding.wheelValue(-dx),
            wheel3: 0
        ) else {
            return
        }
        // Placed at the drawn position: an event with no location routes to the live cursor, so nudging the physical mouse could scroll a different window silently.
        event.location = cursor
        event.post(tap: .cghidEventTap)
    }

    func nudgePointer(dx: Double, dy: Double) {
        guard dx.isFinite, dy.isFinite else { return }
        let now = DispatchTime.now()
        let idle = joystick.lastNudgeAt.map { now.uptimeNanoseconds - $0.uptimeNanoseconds } ?? .max
        joystick.lastNudgeAt = now

        var origin = cursor
        if idle > Self.joystickResyncGap {
            // Start of a new gesture: pick up wherever the physical mouse is.
            _ = joystick.takePending()
            origin = CGEvent(source: eventSource)?.location ?? cursor
        }
        joystick.pendingDx += dx
        joystick.pendingDy += dy

        // Posting rate capped, deltas carried forward: posting at .cghidEventTap every frame floods the window server and stutters everything, including display redraws.
        let sincePost = joystick.lastPostedAt.map { now.uptimeNanoseconds - $0.uptimeNanoseconds } ?? .max
        if sincePost >= Self.joystickPostInterval {
            joystick.lastPostedAt = now
            postPendingNudges(from: origin)
        }
        scheduleSettleReport()
    }

    private func postPendingNudges(from origin: CGPoint) {
        let pending = joystick.takePending()
        // Clamped: the origin is wherever the physical mouse was left, and a joystick has no idea where it pushes to, so unclamped it walks off the content and keeps walking.
        cursor = clamped(CGPoint(x: origin.x + pending.dx, y: origin.y + pending.dy), to: mapping)
        postMouse(.mouseMoved, at: cursor, button: .left)
    }

    private func scheduleSettleReport() {
        joystick.settleReport?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.joystickSettled() }
        joystick.settleReport = item
        queue.asyncAfter(deadline: .now() + Self.joystickSettleDelay, execute: item)
    }

    private func joystickSettled() {
        // The post rate cap holds back a nudge that arrives soon after another, and nothing follows the last one to carry it: without this the pointer stops short of where the phone drew it.
        let hadTail = joystick.hasPending
        if hadTail { postPendingNudges(from: cursor) }
        let real = CGEvent(source: nil)?.location ?? cursor
        inputLog.notice("joystick settled · tail \(hadTail, privacy: .public) · pointer off by \(Int(hypot(real.x - self.cursor.x, real.y - self.cursor.y))) pt")
        guard let mapping else { return }
        onJoystickSettled?(mapping.normalizedPoint(fromGlobal: cursor))
    }
}
