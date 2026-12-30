import PeeringKit
import SwiftUI

/// The top chrome of the screen in front, in screen coordinates, which a notice laid over every screen stays clear of. Which screen is in front is ``TopChromeReports``'s rule; this only makes it observable.
@Observable @MainActor
final class TopChrome {
    private var reports = TopChromeReports()

    var frames: [CGRect] { reports.frames }
    var isOverPicture: Bool { reports.isOverPicture }

    /// Guarded: the reports come out of layout, and writing an unchanged value back into what layout reads starts a loop.
    fileprivate func change(_ change: (inout TopChromeReports) -> Void) {
        var changed = reports
        change(&changed)
        if changed != reports { reports = changed }
    }
}

private struct ReportsTopChrome: ViewModifier {
    let frames: [CGRect]
    let isOverPicture: Bool
    @Environment(TopChrome.self) private var topChrome: TopChrome?
    @State private var screen = UUID()

    func body(content: Content) -> some View {
        content
            .onChange(of: frames) { _, frames in topChrome?.change { $0.update(screen, frames: frames) } }
            // A page pushed over this one leaves it alive but covered, and coming back changes nothing `onChange` watches.
            .onAppear { topChrome?.change { $0.show(screen, frames: frames, isOverPicture: isOverPicture) } }
            .onDisappear { topChrome?.change { $0.hide(screen) } }
    }
}

private struct ReportsBarAbove: ViewModifier {
    @State private var bar = CGRect.zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global).barAbove } action: { bar = $0 }
            .reportsTopChrome([bar], isOverPicture: false)
    }
}

extension CGRect {
    /// To a tenth of a point: a page being slid reports its own size a hair off at every step, and each would count as a change.
    var settled: CGRect {
        func tenth(_ value: CGFloat) -> CGFloat { (value * 10).rounded() / 10 }
        return CGRect(x: tenth(minX), y: tenth(minY), width: tenth(width), height: tenth(height))
    }

    /// The strip from the top of the screen down to this frame, across its width: the bar a page starts under.
    var barAbove: CGRect { CGRect(x: minX, y: 0, width: width, height: max(0, minY)) }
}

extension View {
    /// Says where this screen's top chrome is, and that it has gone when this view has. `isOverPicture` is false for a page of the app's own, where the notice is not chrome and follows the reader's text size further.
    func reportsTopChrome(_ frames: [CGRect], isOverPicture: Bool = true) -> some View {
        modifier(ReportsTopChrome(frames: frames, isOverPicture: isOverPicture))
    }

    /// For a page of the app's own: everything above this view is the screen's top chrome, a navigation bar or a header the page draws itself.
    func reportsBarAbove() -> some View {
        modifier(ReportsBarAbove())
    }
}
