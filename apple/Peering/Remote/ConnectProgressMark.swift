import PeeringKit
import SwiftUI

/// An arc that circles the computer while the connection works, longer as each step is reached. When the session is up the arc gives way to a ring that closes in the state blue, fills, and has a check drawn on it.
///
/// Circling, not filling: a ring that fills to a creeping fraction reads as a stalled one whenever the cover leaves before the last step (a first pairing hands over to its code at about half). An arc that is still moving never claims to be anywhere in particular.
struct ConnectProgressMark: View {
    let stage: Int
    let isComplete: Bool
    var diameter: CGFloat = 56

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.computerFrame) private var frame
    /// How far the steps have got, 0 to 1, creeping while a step is pending. Sets the arc's length.
    @State private var reached: Double
    @State private var closed: CGFloat = 0
    @State private var checkDrawn: CGFloat = 0

    /// Starts at its step's length: the screen rebuilds the mark when the wallpaper arrives, and from nothing the arc visibly jumped back.
    init(stage: Int, isComplete: Bool, diameter: CGFloat = 56) {
        self.stage = stage
        self.isComplete = isComplete
        self.diameter = diameter
        _reached = State(initialValue: ConnectProgress.fraction(stage: stage, secondsInStage: 0))
    }

    private var symbol: String {
        switch frame {
        case .macBook, .olderMacBook: "laptopcomputer"
        case .iMac: "desktopcomputer"
        case .macMini: "macmini"
        case .windowsPC: "pc"
        }
    }

    private var lineWidth: CGFloat { max(2.5, diameter * 0.055) }

    /// One turn, in seconds.
    private static let turnSeconds = 1.15

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.16), lineWidth: lineWidth)
            waiting
                .opacity(isComplete ? 0 : 1)
            // Fills as the ring closes, so success is one solid blue mark.
            Circle()
                .fill(ColorPalette.accent)
                .scaleEffect(0.5 + 0.5 * closed)
                .opacity(closed)
            Circle()
                .trim(from: 0, to: closed)
                .stroke(ColorPalette.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: symbol)
                .font(.system(size: diameter * 0.36, weight: .light))
                .foregroundStyle(.white.opacity(0.85))
                .opacity(isComplete ? 0 : 1)
            CheckMark()
                .trim(from: 0, to: checkDrawn)
                .stroke(.white, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                .frame(width: diameter * 0.3, height: diameter * 0.22)
        }
        .frame(width: diameter, height: diameter)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isComplete)
        .task(id: stage) { await follow(stage: stage) }
        .onChange(of: isComplete, initial: true) { _, complete in
            guard complete else { return }
            close()
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var waiting: some View {
        if reduceMotion {
            Circle()
                .trim(from: 0, to: arcLength)
                .stroke(.white, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        } else {
            ConnectSpinnerArc(length: arcLength, lineWidth: lineWidth, turnSeconds: Self.turnSeconds)
        }
    }

    private var arcLength: Double { 0.12 + 0.38 * reached }

    /// Re-read ten times a second rather than animated for good: a step that takes longer keeps creeping, and a step that arrives lengthens the arc in one ease.
    private func follow(stage: Int) async {
        let began = ContinuousClock.now
        var first = true
        while !Task.isCancelled {
            let elapsed = ContinuousClock.now - began
            let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
            let target = ConnectProgress.fraction(stage: stage, secondsInStage: seconds)
            let animation: Animation? = reduceMotion ? nil : (first ? .easeOut(duration: 0.45) : .linear(duration: 0.12))
            withAnimation(animation) { reached = max(reached, target) }
            first = false
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func close() {
        if reduceMotion {
            closed = 1
            checkDrawn = 1
            return
        }
        withAnimation(.easeOut(duration: 0.32).delay(0.06)) { closed = 1 }
        withAnimation(.easeOut(duration: 0.24).delay(0.24)) { checkDrawn = 1 }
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
