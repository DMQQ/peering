import SwiftUI

/// The card over a picture that cannot be trusted (reconnecting, or connected with nothing arriving). It rests at the
/// bottom at a fixed height, so a changing message never moves the buttons under a finger, and the layer behind takes
/// every touch so nothing lands on the Mac.
struct SessionNoticeCard: View {
    enum Mark { case progress, paused }

    struct Steps: Equatable {
        /// 1-based; the attempt under way.
        let current: Int
        let total: Int
    }

    let mark: Mark
    let title: String
    let detail: String
    var steps: Steps?
    /// Nil while an attempt is under way or about to start: a Retry then does nothing the schedule is not already doing.
    var retry: (() -> Void)?
    let disconnect: () -> Void
    /// The paths a reconnect is moving between; nil when it stays on the one it had.
    var route: (from: String, to: String)?
    /// The foot of the screen under an open sheet, which the card stays clear of.
    var coveredHeight: CGFloat = 0

    private var height: CGFloat { route == nil ? 172 : 210 }

    var body: some View {
        // Centred: pinned to the bottom it sat under the dock and pill, and over a letterboxed picture it floated mid-air.
        ZStack {
            Color.black.opacity(0.18).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    markView.frame(width: 20, height: 20)
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    if let steps { StepTrack(steps: steps) }
                }
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(2, reservesSpace: true)
                    .padding(.top, 8)
                    .contentTransition(.opacity)
                    .animation(Motion.tap, value: detail)
                if let route {
                    PathHandoffView(from: route.from, to: route.to)
                        .padding(.top, 12)
                        .transition(.opacity)
                }
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    Button(action: disconnect) {
                        Label("Disconnect", systemImage: "xmark")
                            .foregroundStyle(.white.opacity(0.9))
                            .actionCapsule()
                            .glassSurface(in: Capsule(), interactive: true)
                    }
                    .buttonStyle(RailButtonStyle(scale: 0.96, haptic: true))
                    if let retry {
                        Button(action: retry) {
                            Label("Retry now", systemImage: "arrow.clockwise")
                                .foregroundStyle(.white)
                                .actionCapsule()
                                .background(ColorPalette.accent, in: Capsule())
                        }
                        .buttonStyle(RailButtonStyle(scale: 0.96, haptic: true))
                        .transition(.opacity)
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: 440)
            .frame(height: height)
            .glassSurface(in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.bottom, coveredHeight)
            .animation(Motion.settle, value: coveredHeight)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder private var markView: some View {
        switch mark {
        case .progress:
            ProgressView().controlSize(.small).tint(.white.opacity(0.85))
        case .paused:
            Image(systemName: "pause.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
        }
    }
}

/// One segment per attempt: spent ones bright, the one under way breathing, the rest faint.
private struct StepTrack: View {
    let steps: SessionNoticeCard.Steps

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...max(steps.total, 1), id: \.self) { index in
                if index == steps.current {
                    // A phase animator, not repeatForever, which a re-layout (every new message) cancels.
                    Capsule()
                        .fill(.white)
                        .frame(width: 18, height: 4)
                        .phaseAnimator(reduceMotion ? [0.95] : [0.4, 0.95]) { view, level in view.opacity(level) } animation: { _ in
                            .easeInOut(duration: 0.9)
                        }
                } else {
                    Capsule()
                        .fill(.white.opacity(index < steps.current ? 0.85 : 0.18))
                        .frame(width: 10, height: 4)
                }
            }
        }
        .animation(Motion.settle, value: steps)
        .accessibilityElement()
        .accessibilityLabel(Text("Attempt \(steps.current) of \(steps.total)"))
    }
}

private extension View {
    func actionCapsule() -> some View {
        font(.system(size: 14, weight: .semibold))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .frame(height: InputBar.height)
            .contentShape(Capsule())
    }
}
