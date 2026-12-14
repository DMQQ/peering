import Foundation

/// Which source changes send the picture's zoom and pan back to the fit.
public enum ViewResetRule {
    /// A zoom and pan describe one screen or window, so another one starts at the fit. An arrangement (the mosaic) has its own hero animation that carries the zoom, so it is left to that; so is a request for what is already shown.
    public static func sourceChangeResets(from current: String?, to next: String) -> Bool {
        guard current != next else { return false }
        return !isArrangement(current) && !isArrangement(next)
    }

    private static func isArrangement(_ stableID: String?) -> Bool {
        stableID?.hasPrefix("mosaic:") == true
    }
}
