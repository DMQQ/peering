import PeeringKit
import SwiftUI

struct AgentCardStatus: Equatable {
    var working = 0
    var needsYou = 0
    var chats = 0
    var lastUsed: String
}

/// The agents on the Mac, for the card the hub's + opens into. The glass is the card's own.
struct AgentPickerCard: View {
    let agents: [TerminalAgent]
    let status: (TerminalAgent) -> AgentCardStatus
    /// The list scrolls past this, as it must on a phone held sideways.
    let maxHeight: CGFloat
    let select: (TerminalAgent) -> Void

    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 62

    private static let padding: CGFloat = 10

    private var fullHeight: CGFloat { CGFloat(agents.count) * rowHeight + 2 * Self.padding }

    var body: some View {
        Group {
            if fullHeight <= maxHeight {
                rows.simultaneousGesture(SlidePick.agentPicker.drag)
            } else {
                // No sliding here: the drag moves the rows under the finger, and lifting would pick whichever arrived.
                ScrollView { rows }
                    .scrollIndicators(.hidden)
            }
        }
        // The card is laid out at its own size, where a scroll view has none.
        .frame(width: 290, height: min(fullHeight, maxHeight))
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(agents) { agent in
                AgentPickerRow(agent: agent, status: status(agent)) { select(agent) }
                    .frame(height: rowHeight)
                    .slideTarget(agent.id, on: SlidePick.agentPicker) { select(agent) }
            }
        }
        .padding(Self.padding)
    }
}

/// One agent: who it is and what it is doing right now.
private struct AgentPickerRow: View {
    let agent: TerminalAgent
    let status: AgentCardStatus
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: 12) {
                AgentMark(symbol: agent.symbol, size: 34)
                    .foregroundStyle(ColorPalette.ink)
                    .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: agent.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(ColorPalette.ink)
                    statusLine.font(.caption)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
    }

    @ViewBuilder
    private var statusLine: some View {
        if status.needsYou > 0 {
            Label("\(status.needsYou) waiting on you", systemImage: "hand.raised.fill")
                .foregroundStyle(ColorPalette.caution)
        } else if status.working > 0 {
            Label("\(status.working) working", systemImage: "circle.fill")
                .foregroundStyle(.white.opacity(0.85))
        } else if status.chats > 0 {
            Text("\(status.chats) open · \(status.lastUsed)")
                .foregroundStyle(ColorPalette.onGlassSecondary)
        } else {
            Text(verbatim: status.lastUsed)
                .foregroundStyle(ColorPalette.onGlassSecondary)
        }
    }
}
