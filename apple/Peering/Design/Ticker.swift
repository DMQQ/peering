import PeeringKit
import SwiftUI

/// One line that never wraps: content wider than its slot rests, slides across once at reading pace, and rests again.
struct Ticker: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var contentWidth: CGFloat = 0
    @State private var availableWidth: CGFloat = 0
    @State private var isSliding = false
    @State private var crossingBegan = Date.now

    let content: AnyView
    var motion = TickerMotion()

    private static let fadeWidth: CGFloat = 14

    var body: some View {
        // Driven by the clock, not a repeating animation: the figures in the line change twice a second, and each re-layout cancelled a `repeatForever`.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isSliding || reduceMotion)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(crossingBegan)
            let isDone = motion.crossingIsDone(sinceCrossingBegan: elapsed, contentWidth: contentWidth)
            // Zero on the frame a crossing ends: the copy stands where the line rests, so nothing is seen to move.
            let offset = isSliding && !reduceMotion && !isDone ? motion.offset(sinceCrossingBegan: elapsed) : 0
            line(offset: offset)
                .onChange(of: isDone) { if isDone { crossingBegan = timeline.date } }
        }
        .onChange(of: contentWidth) { updateSliding() }
        .onChange(of: availableWidth) { updateSliding() }
    }

    private func updateSliding() {
        let slides = motion.slides(contentWidth: contentWidth, availableWidth: availableWidth, wasSliding: isSliding)
        guard slides != isSliding else { return }
        isSliding = slides
        crossingBegan = .now
    }

    /// No scroll view: one re-laid the line out, and showed it, each time a figure changed its width.
    private func line(offset: CGFloat) -> some View {
        HStack(spacing: motion.gap) {
            content
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { contentWidth = $0 }
            if isSliding, !reduceMotion {
                content.fixedSize().accessibilityHidden(true)
            }
        }
        .offset(x: -offset)
        // A floor of zero, or the frame grows to the line's own width and pushes the pill's other contents out.
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .clipped()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { availableWidth = $0 }
        .mask { edgeFade(offset: offset) }
    }

    /// The line leaves under a fade, not a cut, and the fade comes and goes with its position, so no edge switches on.
    private func edgeFade(offset: CGFloat) -> some View {
        let leading = motion.leadingEdgeOpacity(offset: offset, contentWidth: contentWidth, fadeWidth: Self.fadeWidth)
        let overflows = contentWidth > availableWidth
        return HStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(leading), .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fadeWidth)
            Color.black
            LinearGradient(colors: [.black, .black.opacity(overflows ? 0 : 1)], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fadeWidth)
        }
    }
}
