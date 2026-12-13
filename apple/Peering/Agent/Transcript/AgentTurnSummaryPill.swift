import PeeringKit
import RemoteCore
import SwiftUI

struct AgentTurnSummaryPill: View {
    let summary: AgentTurnSummary

    var body: some View {
        HStack(spacing: 6) {
            if summary.stopped {
                Text("Stopped")
            } else if !summary.ok {
                Text("Failed")
                    .foregroundStyle(ColorPalette.danger)
            }
            if let cost = summary.costUSD {
                Text(cost.formatted(.currency(code: "USD").precision(.fractionLength(2...4))))
            }
            if let input = summary.inputTokens, let output = summary.outputTokens {
                Text("\(input) in / \(output) out")
            }
            if let duration = summary.duration {
                Text(TerminalCommandFinishDetector.spokenDuration(duration))
            }
        }
        .font(.caption2.monospaced())
        .foregroundStyle(.white.opacity(0.45))
        .padding(.top, 2)
    }
}

#if DEBUG
#Preview("Finished, with cost and tokens") {
    AgentTurnSummaryPill(summary: AgentTurnSummary(ok: true, costUSD: 0.0412, inputTokens: 21_300, outputTokens: 3_900, duration: 84))
        .agentPreviewCanvas()
}

#Preview("Stopped by the user") {
    AgentTurnSummaryPill(summary: AgentTurnSummary(ok: true, stopped: true, duration: 12))
        .agentPreviewCanvas()
}

#Preview("Failed") {
    AgentTurnSummaryPill(summary: AgentTurnSummary(ok: false, duration: 9))
        .agentPreviewCanvas()
}
#endif
