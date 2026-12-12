import SwiftUI

/// The route a reconnect is moving between, such as LAN to RELAY: the old path dims, a light runs along the link and
/// the new one lights in the accent, so a change of network reads as a move rather than a failure.
struct PathHandoffView: View {
    let from: String
    let to: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            chip(from, lit: false)
            TimelineView(.animation(paused: reduceMotion)) { context in
                Canvas { canvas, size in
                    let midY = size.height / 2
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: midY))
                    line.addLine(to: CGPoint(x: size.width, y: midY))
                    canvas.stroke(line, with: .color(.white.opacity(0.18)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 4]))
                    let phase = reduceMotion ? 1 : (context.date.timeIntervalSinceReferenceDate / 1.1).truncatingRemainder(dividingBy: 1)
                    let x = size.width * phase
                    let dot = Path(ellipseIn: CGRect(x: x - 3, y: midY - 3, width: 6, height: 6))
                    canvas.drawLayer { glow in
                        glow.addFilter(.blur(radius: 3))
                        glow.fill(dot, with: .color(ColorPalette.accent))
                    }
                    canvas.fill(dot, with: .color(.white.opacity(sin(.pi * phase) * 0.9 + 0.1)))
                }
            }
            .frame(height: 12)
            chip(to, lit: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Moving from \(from) to \(to)"))
    }

    private func chip(_ title: String, lit: Bool) -> some View {
        Text(verbatim: title)
            .font(.caption.weight(.bold))
            .foregroundStyle(lit ? .white : .white.opacity(0.45))
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(lit ? ColorPalette.accent : .white.opacity(0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(lit ? 0 : 0.14)))
            .shadow(color: ColorPalette.accent.opacity(lit ? 0.5 : 0), radius: 8)
            .contentTransition(.opacity)
    }
}
