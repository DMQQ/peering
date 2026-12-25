import SwiftUI

/// A mesh gradient in the agent's own colour, its inner points drifting, behind a chat that has not started. The one place a hue beyond the state blue is allowed, by the owner's choice.
struct AgentBackdrop: View {
    let agentID: String?

    var body: some View {
        LiveTimeline { tick in
            let time = tick.date.timeIntervalSinceReferenceDate
            MeshGradient(width: 3, height: 4, points: Self.points(at: time), colors: colors, smoothsColors: true)
        }
        // Gone before the suggestions start, so their text sits on the plain page.
        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.5), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The corners and sides stay on their edges; only what is inside, and how far down the sides reach, moves.
    private static func points(at time: TimeInterval) -> [SIMD2<Float>] {
        func wave(_ speed: Double, _ phase: Double, _ reach: Float) -> Float { Float(sin(time * speed + phase)) * reach }
        return [
            [0, 0], [0.5 + wave(0.41, 0, 0.28), 0], [1, 0],
            [0, 0.33 + wave(0.53, 1, 0.12)], [0.5 + wave(0.67, 2, 0.32), 0.3 + wave(0.47, 3, 0.16)], [1, 0.33 + wave(0.37, 4, 0.12)],
            [0, 0.66 + wave(0.43, 5, 0.1)], [0.5 + wave(0.59, 6, 0.3), 0.66 + wave(0.71, 7, 0.14)], [1, 0.66 + wave(0.5, 8, 0.1)],
            [0, 1], [0.5, 1], [1, 1],
        ]
    }

    private var colors: [Color] {
        let hue = Self.hue(of: agentID)
        let page = ColorPalette.backdrop
        func lit(_ amount: Double) -> Color { page.mix(with: hue, by: amount) }
        return [
            lit(0.12), lit(0.34), lit(0.08),
            lit(0.46), lit(0.72), lit(0.22),
            lit(0.10), lit(0.40), lit(0.30),
            page, page, page,
        ]
    }

    private static func hue(of agentID: String?) -> Color {
        switch agentID {
        case "claude": Color(red: 0.84, green: 0.45, blue: 0.31)
        case "codex": Color(red: 0.36, green: 0.72, blue: 0.62)
        case "gemini": Color(red: 0.45, green: 0.50, blue: 0.95)
        case "opencode": Color(red: 0.78, green: 0.68, blue: 0.40)
        default: ColorPalette.accent
        }
    }
}

#if DEBUG
#Preview("Claude") {
    AgentBackdrop(agentID: "claude")
        .background(ColorPalette.backdrop)
}
#endif
