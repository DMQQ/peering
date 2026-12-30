import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore

/// The pointer on its way to where the phone last put it. All of it on the injector's queue.
extension InputInjector {
    struct GlideInProgress {
        var glide: PointerGlide
        var steppedAt: DispatchTime
        let timer: DispatchSourceTimer
    }

    private static let glideInterval: TimeInterval = 1.0 / 120
    /// After this long the Mac's own mouse may have moved the pointer. Sooner, the system still reports a place behind the last one posted, and a glide from there would step back.
    private static let glideResyncGap: UInt64 = 250_000_000

    func glidePointer(to location: CGPoint) {
        if glideInProgress != nil {
            glideInProgress?.glide.aim(at: location)
            return
        }
        let glide = PointerGlide(from: glideStart, to: location)
        guard glide.isMoving else { return postPointer(at: location) }
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        timer.schedule(deadline: .now(), repeating: Self.glideInterval, leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in self?.stepGlide() }
        // One interval back, so the first step moves.
        glideInProgress = GlideInProgress(glide: glide, steppedAt: .now() - Self.glideInterval, timer: timer)
        timer.resume()
    }

    private var glideStart: CGPoint {
        let idle = pointerPostedAt.map { DispatchTime.now().uptimeNanoseconds - $0.uptimeNanoseconds } ?? .max
        return idle > Self.glideResyncGap ? CGEvent(source: nil)?.location ?? cursor : cursor
    }

    /// Straight to the end of the glide. Before anything that acts where the pointer is: a click must land where the phone drew it, not part of the way there.
    func finishGlide() {
        guard let target = glideInProgress?.glide.target else { return }
        dropGlide()
        postPointer(at: target)
    }

    func dropGlide() {
        glideInProgress?.timer.cancel()
        glideInProgress = nil
    }

    func postPointer(at location: CGPoint) {
        cursor = location
        pointerPostedAt = .now()
        let held = posted.newestButton
        postMouse(moveType(holding: held), at: location, button: cgButton(held ?? .left))
    }

    private func stepGlide() {
        guard var running = glideInProgress else { return }
        let now = DispatchTime.now()
        running.glide.step(by: TimeInterval(now.uptimeNanoseconds - running.steppedAt.uptimeNanoseconds) / 1_000_000_000)
        running.steppedAt = now
        glideInProgress = running
        postPointer(at: running.glide.position)
        if !running.glide.isMoving { dropGlide() }
    }
}
