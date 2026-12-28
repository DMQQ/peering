import PeeringKit
import RemoteCore
import SwiftUI

struct AgentQueuedRow: View {
    let text: String
    let position: Int
    let total: Int
    let remove: () -> Void

    var body: some View {
        HStack {
            Spacer(minLength: 40)
            VStack(alignment: .trailing, spacing: 5) {
                AgentPlainText(text: text)
                    .opacity(0.6)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    // The resting tone and not the sent bubble's blue: it has not been sent.
                    .background(ColorPalette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.system(size: 9, weight: .medium))
                        .symbolEffect(.pulse)
                    Text(label)
                        .font(.system(size: 10.5))
                }
                .foregroundStyle(.white.opacity(0.4))
            }
            .contextMenu {
                Button("Remove from queue", systemImage: "xmark", role: .destructive, action: remove)
                    .menuDanger()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Queued, not started yet"))
    }

    private var label: LocalizedStringKey {
        total > 1 ? "Queued, \(position) of \(total), not started" : "Queued, starts when this turn ends"
    }
}

#if DEBUG
#Preview("First of two queued") {
    AgentQueuedRow(text: "Then run the linter too.", position: 1, total: 2, remove: {})
        .agentPreviewCanvas()
}

#Preview("Long message, queued") {
    AgentQueuedRow(
        text: "Summarise the change for the pull request, and list every route that now shows the discounted total so the reviewer can check them.",
        position: 2, total: 2, remove: {}
    )
    .agentPreviewCanvas()
}
#endif
