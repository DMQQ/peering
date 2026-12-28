import CoreGraphics
import Foundation

extension VirtualDisplay {
    // MARK: - The window server's view

/// CGGetActiveDisplayList, not NSScreen.screens: a virtual display may or may not be in AppKit's list.
    static func activeDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        guard CGGetActiveDisplayList(32, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    /// Suspends between looks. The main run loop has to go on turning: the window server waits for it to answer a display change, and a main thread asleep never saw the display it had made.
    @MainActor
    static func wait(timeout: Duration, until condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if condition() { return true }
            guard (try? await Task.sleep(for: .milliseconds(50))) != nil else { break }
        }
        return condition()
    }

    /// The same for a caller that cannot suspend. On the main thread the run loop is turned and not slept through, for the reason above.
    static func waitTurningRunLoop(timeout: TimeInterval, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            if Thread.isMainThread {
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            } else {
                Thread.sleep(forTimeInterval: 0.05)
            }
        }
        return condition()
    }

/// Public API on purpose: the one step of rotation with a documented entry point.
    static func applyMode(_ displayID: CGDirectDisplayID, size: CGSize) -> Bool {
        guard let modes = CGDisplayCopyAllDisplayModes(displayID, nil) as? [CGDisplayMode],
              let target = modes.first(where: {
                  $0.pixelWidth == Int(size.width) && $0.pixelHeight == Int(size.height)
              })
        else { return false }
        return CGDisplaySetDisplayMode(displayID, target, nil) == CGError.success
    }

/// others excludes displayID, so the first virtual display lands beside the built-in panel and later ones beside the previous. With nothing else active the origin is left alone.
    static func placeBesideExistingDisplays(_ displayID: CGDirectDisplayID) {
        let others = activeDisplayIDs().filter { $0 != displayID }
        guard !others.isEmpty else { return }
        let bounds = others.map(CGDisplayBounds)
        let rightEdge = bounds.map(\.maxX).max() ?? 0
        let top = bounds.map(\.minY).min() ?? 0

        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else { return }
        CGConfigureDisplayOrigin(config, displayID, Int32(rightEdge), Int32(top))
        // .forSession, not .permanently: a permanent entry would leave a phantom arrangement once the display is gone.
        CGCompleteDisplayConfiguration(config, .forSession)
    }

/// 460 ppi; only the descriptor's bookkeeping uses it.
    static func millimetres(for size: CGSize) -> CGSize {
        let millimetresPerPixel = 25.4 / 460
        return CGSize(width: size.width * millimetresPerPixel, height: size.height * millimetresPerPixel)
    }
}
