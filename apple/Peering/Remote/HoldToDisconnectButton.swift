import SwiftUI
import UIKit

/// The expanded pill's Quit: held, not tapped, because a stray thumb lands on the pill. A button that fills, not a track with a thumb, which read as something to drag.
struct HoldToDisconnectButton: View {
    /// Told while a finger is down, so a panel that closes itself does not close under it.
    var onHoldingChanged: (Bool) -> Void = { _ in }
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0
    @State private var isHolding = false
    @State private var isDone = false

    private static let holdDuration = 0.5
    /// The finish is shown before the session ends, so the press reads as having landed rather than as the pill vanishing.
    private static let finishHold: Duration = .milliseconds(450)
    private let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isDone ? "checkmark" : "power")
                .font(.system(size: 14, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
                .rotationEffect(.degrees(isHolding && !reduceMotion ? 90 * progress : 0))
            Text(label)
                .font(.system(size: 14, weight: .semibold))
                .contentTransition(.opacity)
        }
        .foregroundStyle(isHolding || isDone ? Color.white : ColorPalette.danger)
        .frame(maxWidth: .infinity, minHeight: 46)
        // No glass of its own: inside the pill's glass a second layer read as a grey plate.
        .background(ColorPalette.danger.opacity(0.12), in: shape)
        .background { fill }
        .overlay(shape.strokeBorder(ColorPalette.danger.opacity(0.35 + 0.65 * progress), lineWidth: 1 + progress))
        .scaleEffect(isDone && !reduceMotion ? 1.03 : (isHolding ? 0.98 : 1))
        .contentShape(shape)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isDone)
        .animation(.easeOut(duration: 0.2), value: isHolding)
        .onLongPressGesture(minimumDuration: Self.holdDuration, maximumDistance: 30) {
            finish()
        } onPressingChanged: { pressing in
            guard !isDone else { return }
            isHolding = pressing
            onHoldingChanged(pressing)
            if pressing { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            withAnimation(pressing ? .linear(duration: Self.holdDuration) : .easeOut(duration: 0.25)) {
                progress = pressing ? 1 : 0
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Disconnect"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { finish() }
    }

    private var label: String {
        if isDone { return String(localized: "Disconnecting") }
        return isHolding ? String(localized: "Keep holding") : String(localized: "Hold to disconnect")
    }

    /// Deepens as it fills: the red is faint at the first touch and full at the end.
    private var fill: some View {
        GeometryReader { proxy in
            LinearGradient(
                colors: [ColorPalette.danger.opacity(0.55 + 0.45 * progress), ColorPalette.danger],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: proxy.size.width * (isDone ? 1 : progress))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .clipShape(shape)
    }

    private func finish() {
        guard !isDone else { return }
        isDone = true
        isHolding = false
        progress = 1
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        Task {
            try? await Task.sleep(for: Self.finishHold)
            action()
        }
    }
}
