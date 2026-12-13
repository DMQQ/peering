import SwiftUI

/// The model's reasoning, folded away until asked for: it is the working, not the answer.
struct AgentReasoningRow: View {
    let text: String
    let isExpanded: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: toggle) {
                HStack(spacing: 6) {
                    Image(systemName: "brain")
                        .font(.caption)
                    Text(String(localized: "Thinking"))
                        .font(.footnote.weight(.medium))
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.white.opacity(0.5))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.07))
        }
    }
}

#if DEBUG
#Preview("Reasoning, collapsed") {
    AgentReasoningRow(text: AgentChatPreviewData.thinkingText, isExpanded: false, toggle: {})
        .agentPreviewCanvas()
}

#Preview("Reasoning, expanded") {
    AgentReasoningRow(text: AgentChatPreviewData.thinkingText, isExpanded: true, toggle: {})
        .agentPreviewCanvas()
}
#endif
