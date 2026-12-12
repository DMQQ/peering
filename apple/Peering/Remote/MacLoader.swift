import SwiftUI

/// A small Mac drawn as a line, with a stroke of light running round it while the connection forms.
struct MacLoader: View {
    var size: CGFloat = 34
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let head = reduceMotion ? 1 : (context.date.timeIntervalSinceReferenceDate / 1.6).truncatingRemainder(dividingBy: 1)
            let style = StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
            ZStack {
                LaptopOutline().stroke(.white.opacity(0.22), style: style)
                LaptopOutline().trim(from: max(0, head - 0.3), to: head).stroke(.white, style: style)
                // The trim cannot wrap past the end of the path, so the tail that crossed the start is drawn from the end.
                if head < 0.3 {
                    LaptopOutline().trim(from: 1 - (0.3 - head), to: 1).stroke(.white, style: style)
                }
            }
            .shadow(color: .white.opacity(0.5), radius: 4)
        }
        .frame(width: size, height: size * 0.68)
        .accessibilityHidden(true)
    }
}

/// A laptop as one path: the screen, then the base under it.
private nonisolated struct LaptopOutline: Shape {
    func path(in rect: CGRect) -> Path {
        let screen = CGRect(x: rect.width * 0.12, y: 0, width: rect.width * 0.76, height: rect.height * 0.8)
        var path = Path(roundedRect: screen, cornerRadius: rect.width * 0.06, style: .continuous)
        let baseY = rect.maxY - rect.height * 0.06
        path.move(to: CGPoint(x: rect.minX, y: baseY))
        path.addLine(to: CGPoint(x: rect.maxX, y: baseY))
        return path
    }
}
