import SwiftUI

private struct Sheen: ViewModifier {
    /// Whether the light is running. A page-style `TabView` builds neighbouring pages, so without this a heading would run timelines behind unseen pages.
    var active: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCoveredBySession) private var isCoveredBySession

    /// Light crossing light is nothing, so this paints as well as lights.
    static let paint: CGFloat = 0.78

    func body(content: Content) -> some View {
        content
            .foregroundStyle(ColorPalette.ink.opacity(Self.paint))
            .overlay {
                if active, !reduceMotion, !isCoveredBySession {
                    Sweep { content }
                }
            }
    }

    /// Its own view so the clock starts when the light does: `@State` on the modifier survives stop and start, so a returning page resumed mid-cycle with a band in the middle of the name.
    private struct Sweep<Mask: View>: View {
        @ViewBuilder var mask: () -> Mask

        @State private var began = Date()

        private static var crossing: TimeInterval { 1.6 }
        private static var cycle: TimeInterval { 4.2 }

        var body: some View {
            GeometryReader { geometry in
                let width = geometry.size.width
                let height = geometry.size.height
                // A timeline rather than `repeatForever` from `onAppear`: a re-layout cancels the repeat and `onAppear` never refires, leaving a sweep that ran once and stopped.
                TimelineView(.periodic(from: .now, by: 1.0 / 20.0)) { context in
                    band(width: width, height: height, elapsed: context.date.timeIntervalSince(began))
                }
                .mask { mask() }
            }
            .allowsHitTesting(false)
        }

        private func band(width: CGFloat, height: CGFloat, elapsed: TimeInterval) -> some View {
            // The crossing is the first two fifths of a cycle, so the light pauses off either end rather than looping.
            let progress = min(max(elapsed.truncatingRemainder(dividingBy: Self.cycle) / Self.crossing, 0), 1)
            return LinearGradient(
                stops: [
                    .init(color: .white.opacity(0), location: 0),
                    .init(color: .white.opacity(0.9), location: 0.5),
                    .init(color: .white.opacity(0), location: 1)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            // A third of the name wide: narrower reads as a scanning bar, wider has no edge.
            .frame(width: width * 0.34, height: height)
            .offset(x: (progress * 3 - 1.5) * width)
            .frame(width: width, height: height)
        }
    }
}

extension EnvironmentValues {
    /// True for the tabs while a session is drawn over them. Trap: they stay mounted there, and the wordmark's sweep kept redrawing twenty times a second behind every session.
    @Entry var isCoveredBySession = false
}

extension View {
    func sheen(active: Bool = true) -> some View {
        modifier(Sheen(active: active))
    }
}
