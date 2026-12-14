import PeeringKit
import SwiftUI

/// Fades the edge of a sideways-paging dock that has more behind it, and moves the row once, the first time it is on screen, so it reads as scrollable.
struct DockPagingHintModifier: ViewModifier {
    let hint: DockPagingHint
    let pageCount: Int
    let isOnFirstPage: Bool
    @Binding var nudge: CGFloat

    @AppStorage(PreferenceKeys.dockNudgeShown) private var nudgeShown = false

    func body(content: Content) -> some View {
        content
            .mask(edgeFade)
            .task(id: pageCount) { await runNudgeIfDue() }
    }

    /// The trailing edge keeps a quarter of its strength, so the page peeking in stays visible and is not erased.
    private var edgeFade: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [hint.hasPrevious ? .clear : .black, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fadeWidth)
            Color.black
            LinearGradient(colors: [.black, hint.hasNext ? .black.opacity(0.25) : .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fadeWidth)
        }
    }

    private func runNudgeIfDue() async {
        guard DockPagingHint.shouldNudge(pageCount: pageCount, alreadyShown: nudgeShown, isOnFirstPage: isOnFirstPage) else { return }
        // After the screen has settled, so the move is seen and not spent under the connecting fade.
        try? await Task.sleep(for: .seconds(1.6))
        guard !Task.isCancelled else { return }
        nudgeShown = true
        withAnimation(.easeOut(duration: 0.35)) { nudge = -Self.nudgeDistance }
        try? await Task.sleep(for: .milliseconds(380))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { nudge = 0 }
    }

    static let fadeWidth: CGFloat = 14
    static let nudgeDistance: CGFloat = 40
}

extension View {
    func dockPagingHint(_ hint: DockPagingHint, pageCount: Int, isOnFirstPage: Bool, nudge: Binding<CGFloat>) -> some View {
        modifier(DockPagingHintModifier(hint: hint, pageCount: pageCount, isOnFirstPage: isOnFirstPage, nudge: nudge))
    }
}
