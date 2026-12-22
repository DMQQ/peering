import PeeringKit
import SwiftUI

/// An arc that circles a laptop while the connection works, longer as each step is reached. When the session is up the arc gives way to a ring that closes in the state blue, fills, and has a check drawn on it.
///
/// Circling, not filling: a ring that fills to a creeping fraction reads as a stalled one whenever the cover leaves before the last step (a first pairing hands over to its code at about half). An arc that is still moving never claims to be anywhere in particular.
struct ConnectProgressMark: View {
    let stage: Int
    let isComplete: Bool
    var diameter: CGFloat = 56

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isComplete)
        .task(id: stage) { await follow(stage: stage) }
        .onChange(of: isComplete, initial: true) { _, complete in
            guard complete else { return }
            close()
        }
        .accessibilityHidden(true)
    }

    /// Driven by the clock, not by a repeating animation: SwiftUI cancels a `repeatForever` when the view re-lays out, and this screen re-lays out as its captions change.
    @ViewBuilder
    private var waiting: some View {
        if reduceMotion {
            arc(length: 0.12 + 0.38 * reached, turns: 0)
        } else {
            TimelineView(.animation) { context in
                let seconds = context.date.timeIntervalSinceReferenceDate
                let turns = seconds / Self.turnSeconds
                // The tail catches up with the head and falls behind again, so the arc breathes as it travels.
                let breath = 0.5 + 0.5 * sin(seconds * 2 * .pi / (Self.turnSeconds * 1.6))
                arc(length: (0.12 + 0.38 * reached) * (0.72 + 0.28 * breath), turns: turns)
            }
        }
    }

    private func arc(length: Double, turns: Double) -> some View {
        Circle()
            .trim(from: 0, to: min(max(length, 0.05), 0.9))
            .stroke(.white, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .rotationEffect(.degrees(-90 + 360 * turns.truncatingRemainder(dividingBy: 1)))
    }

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
