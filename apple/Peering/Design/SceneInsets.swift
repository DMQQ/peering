import Observation
import UIKit

/// The window's safe-area insets, read on the next run-loop turn rather than when a view asks.
/// Trap: `UIWindow.safeAreaInsets` asks SwiftUI whether the status bar is hidden, so reading it from a view body re-entered the graph mid-update; AttributeGraph hit a cycle and the main thread spun until the scene-update watchdog killed the app (0x8BADF00D).
/// Observable, so a view that read a stale value draws again once the real one lands; written only on a change, so that redraw cannot queue another.
@MainActor @Observable
final class SceneInsets {
    static let shared = SceneInsets()

    private(set) var trailing: CGFloat = 0
    private(set) var bottom: CGFloat = 0
    private(set) var top: CGFloat = 0
    private(set) var housingIsTrailing = false
    @ObservationIgnored private var refreshQueued = false

    private init() {}

    func refreshSoon() {
        guard !refreshQueued else { return }
        refreshQueued = true
        DispatchQueue.main.async { [self] in
            refreshQueued = false
            let insets = DeviceScene.window?.windows.first?.safeAreaInsets ?? .zero
            if trailing != insets.right { trailing = insets.right }
            if bottom != insets.bottom { bottom = insets.bottom }
            if top != insets.top { top = insets.top }
            // Turned end for end, no size or inset changes: only the orientation says where the sensor housing went.
            let isTrailing = DeviceScene.window?.effectiveGeometry.interfaceOrientation == .landscapeLeft
            if housingIsTrailing != isTrailing { housingIsTrailing = isTrailing }
        }
    }
}
