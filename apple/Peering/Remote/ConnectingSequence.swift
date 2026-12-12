import SwiftUI
import UIKit

/// The first connection, told as its real stages. Each stays on screen long enough to be read, because a session that
/// is up before anyone saw it happen reads as less trustworthy, and the finish is held a moment for the same reason.
struct ConnectingSequence: View {
    /// 0 reaching the Mac, 1 securing, 2 waiting for the picture, 3 the picture has arrived.
    let reached: Int
    let hostName: String?
    let finished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0
    @State private var isFinishing = false

    private static let dwell: Duration = .milliseconds(450)
    private static let finaleHold: Duration = .milliseconds(900)
    private static let barWidth: CGFloat = 168

    private var steps: [String] {
        [
            String(localized: "Reaching your Mac"),
            String(localized: "Securing the connection"),
            String(localized: "Starting the picture"),
        ]
    }

    private var caption: String {
        isFinishing ? String(localized: "Connected") : steps[min(shown, steps.count - 1)]
    }

    private var progress: CGFloat {
        isFinishing ? 1 : CGFloat(shown + 1) / CGFloat(steps.count + 1)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.92).ignoresSafeArea()
            VStack(spacing: 0) {
                mark
                    .padding(.bottom, 28)
                Text(hostName ?? String(localized: "Your Mac"))
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(caption)
                    .font(.subheadline)
                    .foregroundStyle(isFinishing ? ColorPalette.accent : .white.opacity(0.55))
                    .id(caption)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 6)),
                        removal: .opacity.combined(with: .offset(y: -6))
                    ))
                    .padding(.top, 6)
                    .padding(.bottom, 26)
                bar
            }
            .padding(.horizontal, 40)
            .animation(.easeInOut(duration: 0.35), value: caption)
            .animation(.easeInOut(duration: 0.45), value: progress)
        }
        .accessibilityElement(children: .combine)
        .task(id: reached) { await catchUp() }
    }

    /// The Mac under a soft light that breathes while the link forms and brightens once it holds.
    private var mark: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(
                    colors: [ColorPalette.accent.opacity(isFinishing ? 0.55 : 0.32), .clear],
                    center: .center, startRadius: 0, endRadius: 70
                ))
                .frame(width: 140, height: 140)
                .phaseAnimator(reduceMotion || isFinishing ? [1] : [0.85, 1.1]) { glow, scale in
                    glow.scaleEffect(scale)
                } animation: { _ in .easeInOut(duration: 1.4) }
            Image(systemName: isFinishing ? "checkmark" : "laptopcomputer")
                .font(.system(size: isFinishing ? 30 : 38, weight: isFinishing ? .bold : .light))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(height: 96)
        .animation(.spring(response: 0.45, dampingFraction: 0.7), value: isFinishing)
    }

    /// A hairline that fills a step at a time, with a highlight running along what is filled.
    private var bar: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.white.opacity(0.1))
            Capsule()
                .fill(ColorPalette.accent)
                .frame(width: Self.barWidth * progress)
                .overlay {
                    if !reduceMotion, !isFinishing {
                        TimelineView(.animation) { context in
                            let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
                            LinearGradient(colors: [.clear, .white.opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: 36)
                                .offset(x: (Self.barWidth * progress + 36) * phase - 36)
                        }
                    }
                }
                .clipShape(Capsule())
        }
        .frame(width: Self.barWidth, height: 3)
    }

    private func catchUp() async {
        while shown < min(reached, steps.count) {
            try? await Task.sleep(for: Self.dwell)
            guard !Task.isCancelled else { return }
            shown += 1
        }
        guard reached >= steps.count, !isFinishing else { return }
        isFinishing = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        try? await Task.sleep(for: Self.finaleHold)
        guard !Task.isCancelled else { return }
        finished()
    }
}
