import AppKit
import CoreGraphics

/// Accessibility queries that land on one of this app's own windows are served in-process on the calling thread, so
/// off the main thread they run SwiftUI's accessibility against its view-graph lock. With the main thread inside a
/// layout that deadlocks the host for good (the picture stops and the window freezes), so callers check here first.
enum OwnWindows {
    /// Read from the window server, not AppKit: NSWindow is main-thread state. Every window of ours counts, whatever its
    /// alpha or layer: the hit test still lands on a window that clicks pass through (the privacy curtain did, and froze
    /// the host), and which window is on top does not matter when any one of them could answer.
    static func contains(_ point: CGPoint) -> Bool {
        guard let windows = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else { return false }

        let me = getpid()
        return windows.contains { window in
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == me,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds)
            else { return false }
            return rect.contains(point)
        }
    }

    /// True while this app is the active one, when a system-wide focus query would be answered by its own windows.
    static var isFrontmost: Bool {
        NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid()
    }
}
