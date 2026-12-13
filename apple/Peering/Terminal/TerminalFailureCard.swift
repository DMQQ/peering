import PeeringKit
import SwiftUI

/// Why the last command failed, in one line, with the model's fix offered for the field and never sent.
struct TerminalFailureCard: View {
    let explanation: TerminalAssist.FailureExplanation
    let typeFix: (String) -> Void
    let dismiss: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "sparkle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 6) {
                Text(explanation.cause)
                    .font(.footnote)
                    .foregroundStyle(ColorPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let fix = explanation.fix {
                    Button { typeFix(fix) } label: {
                        HStack(spacing: 6) {
                            Text(fix)
                                .font(.system(size: 12, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text(String(localized: "Type it"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .overlay(Capsule().strokeBorder(.white.opacity(0.18)))
                    }
                    .buttonStyle(RailButtonStyle(scale: 0.96, haptic: true))
                    .accessibilityLabel(String(localized: "Type \(fix)"))
                }
            }
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Dismiss"))
        }
        .padding(10)
        .overlay(shape.strokeBorder(.white.opacity(0.12)))
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }
}

#if DEBUG
#Preview("Failure, with a fix") {
    TerminalFailureCard(
        explanation: TerminalPreviewData.failure,
        typeFix: { _ in },
        dismiss: {}
    )
    .padding(16)
    .background(ColorPalette.backdrop)
}

#Preview("Failure, no fix offered") {
    TerminalFailureCard(
        explanation: TerminalAssist.FailureExplanation(
            cause: "The command needs a file that does not exist on this machine, and no change to the command would make it appear.",
            fix: nil
        ),
        typeFix: { _ in },
        dismiss: {}
    )
    .padding(16)
    .background(ColorPalette.backdrop)
}
#endif
