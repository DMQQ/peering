import SwiftUI

/// Where the bar has put the help button. Not observed: the bar moves it on every step of a page being dragged back.
@MainActor
final class HubHelpMeasure {
    /// In screen coordinates.
    var button = CGRect.zero

    /// For the next time the hub opens, so the circle does not move once the page has landed.
    static var lastInset = CGSize(width: 16, height: 0)

    func inset(under bar: CGRect) -> CGSize? {
        guard !button.isEmpty, !bar.isEmpty else { return nil }
        return CGSize(width: bar.maxX - button.maxX, height: button.minY - bar.maxY)
    }
}
