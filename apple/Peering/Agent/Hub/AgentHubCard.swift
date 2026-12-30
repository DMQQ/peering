import PeeringKit
import SwiftUI

struct AgentCardStatus: Equatable {
    var working = 0
    var needsYou = 0
    var chats = 0
    var lastUsed: String
}

/// One agent on the Mac terminals page: who it is and what it is doing right now. Tapping selects it; the dock at the bottom acts on the selection.
struct AgentHubCard: View {
    let agent: TerminalAgent
    let status: AgentCardStatus
    let isSelected: Bool
    /// Set when the card is the closed selector: the mark at its end says it opens a list, with the direction it will go.
    var opens: Bool?
    let select: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isBusy: Bool { status.working > 0 }

    var body: some View {
        Button(action: select) {
            HStack(spacing: 13) {
                tile
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: agent.name)
                        .font(DisplayFont.display(19))
                        .tracking(-0.4)
                        .foregroundStyle(ColorPalette.ink)
                        .lineLimit(1)
                    statusLine
                        .font(.caption)
                }
                Spacer(minLength: 0)
                if let opens {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.55))
                        .rotationEffect(.degrees(opens ? 180 : 0))
                        .frame(width: 30, height: 30)
                        .background(.white.opacity(0.08), in: Circle())
                } else {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20))
                        .foregroundStyle(isSelected ? ColorPalette.ink : .white.opacity(0.25))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: isSelected)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? ColorPalette.accent.opacity(0.22) : ColorPalette.surface,
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
            .runningEdge(isBusy, radius: 22)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(CardPress())
        .animation(.spring(response: 0.38, dampingFraction: 0.66), value: isSelected)
        .animation(Motion.settle, value: status)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var tile: some View {
        ZStack {
            if isBusy, !reduceMotion {
                LiveTimeline { context in
                    let phase = (context.date.timeIntervalSinceReferenceDate / 1.6).truncatingRemainder(dividingBy: 1)
                    RoundedRectangle(cornerRadius: 17 + 8 * phase, style: .continuous)
                        .strokeBorder(.white.opacity(0.4 * (1 - phase)), lineWidth: 1.2)
                        .frame(width: 50 + 18 * phase, height: 50 + 18 * phase)
                }
            }
            AgentMark(symbol: agent.symbol, size: 26)
                .foregroundStyle(ColorPalette.ink)
                .frame(width: 50, height: 50)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .symbolEffect(.pulse, isActive: isBusy)
        }
        .frame(width: 50, height: 50)
    }

    @ViewBuilder
    private var statusLine: some View {
        if status.needsYou > 0 {
            Label("\(status.needsYou) waiting on you", systemImage: "hand.raised.fill")
                .foregroundStyle(ColorPalette.caution)
                .symbolEffect(.pulse)
        } else if status.working > 0 {
            Label("\(status.working) working", systemImage: "circle.fill")
                .foregroundStyle(.white.opacity(0.85))
                .symbolEffect(.pulse)
        } else if status.chats > 0 {
            Text("\(status.chats) open · \(status.lastUsed)")
                .foregroundStyle(.secondary)
        } else {
            Text(verbatim: status.lastUsed)
                .foregroundStyle(.secondary)
        }
    }
}

private struct CardPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.26, dampingFraction: 0.52), value: configuration.isPressed)
    }
}
