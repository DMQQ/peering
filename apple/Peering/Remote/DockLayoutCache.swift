import PeeringKit

/// The stored dock layout, decoded once per change rather than on every frame the dock redraws.
@MainActor
enum DockLayoutCache {
    private static var last: (stored: String, layout: DockLayout)?

    static func layout(_ stored: String) -> DockLayout {
        if let last, last.stored == stored { return last.layout }
        let layout = DockLayout(stored: stored)
        last = (stored, layout)
        return layout
    }
}
