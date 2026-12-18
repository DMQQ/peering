import PeeringKit
import SwiftUI

/// A ring that fills as the connection takes its steps, a laptop inside it. When the session is up the ring closes, turns to the state blue and the laptop gives way to a check drawn in one stroke.
struct ConnectProgressMark: View {
    let stage: Int
    let isComplete: Bool
    var diameter: CGFloat = 56

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress = 0.0
    @State private var checkDrawn: CGFloat = 0

    private var lineWidth: CGFloat { max(2.5, diameter * 0.055) }

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.2), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(isComplete ? ColorPalette.accent : .white, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: "laptopcomputer")
                .font(.system(size: diameter * 0.36, weight: .light))
                .foregroundStyle(.white.opacity(0.85))
                .opacity(isComplete ? 0 : 1)
            CheckMark()
                .trim(from: 0, to: checkDrawn)
                .stroke(.white, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                .frame(width: diameter * 0.3, height: diameter * 0.22)
        }
        .frame(width: diameter, height: diameter)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isComplete)
        .task(id: stage) { await follow(stage: stage) }
        .onChange(of: isComplete) { _, complete in
            guard complete else { return }
            close()
        }
        .accessibilityHidden(true)
    }

    /// Re-read ten times a second rather than animated for good: a step that takes longer keeps creeping, and a step that arrives moves the ring in one ease.
    private func follow(stage: Int) async {
        let began = ContinuousClock.now
        var first = true
        while !Task.isCancelled {
            let elapsed = ContinuousClock.now - began
            let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
            let target = ConnectProgress.fraction(stage: stage, secondsInStage: seconds)
            let animation: Animation? = reduceMotion ? nil : (first ? .easeOut(duration: 0.45) : .linear(duration: 0.12))
            withAnimation(animation) { progress = max(progress, target) }
            first = false
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func close() {
        if reduceMotion {
            progress = 1
            checkDrawn = 1
            return
        }
        withAnimation(.easeOut(duration: 0.25)) { progress = 1 }
        withAnimation(.easeOut(duration: 0.22).delay(0.18)) { checkDrawn = 1 }
    }
}

private nonisolated struct CheckMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.05))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY - rect.height * 0.12))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.12))
        return path
    }
}
