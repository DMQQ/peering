import SwiftUI
import WidgetKit

/// One agent chat on the Agents widget: a tile that says its state, its name, what it is doing with how far along it is, and, when it is waiting, a blue Answer button.
struct AgentChatRow: View {
    let chat: AgentChatSnapshot
    var isStale = false

    var body: some View {
        Link(destination: chat.url) {
            HStack(spacing: 11) {
                AgentStateTile(chat: chat, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(chat.title)
                        .font(WidgetStyle.rowTitle)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(chat.line(isStale: isStale))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(chat.state == .needsYou || chat.state == .failed ? AgentStateTile.tint(chat.state) : .white.opacity(0.55))
                        .lineLimit(1)
                    if chat.hasUnfinishedPlan, !isStale {
                        PlanSegments(done: chat.planDone, total: chat.planTotal, current: AgentStateTile.tint(chat.state))
                            .frame(maxWidth: 130)
                    }
                }
                .privacySensitive()
                Spacer(minLength: 0)
                if chat.state == .needsYou {
                    WidgetActionLabel(title: String(localized: "Answer"), systemImage: "arrow.up.right")
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.3))
                }
            }
        }
    }
}

extension AgentChatSnapshot {
    /// What the chat is doing, in one line.
    func line(isStale: Bool) -> String {
        if isStale { return String(localized: "Open Peering to refresh") }
        switch state {
        case .needsYou: return activity.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "Waiting on you")
        case .working: return activity ?? String(localized: "Working")
        case .finished: return String(localized: "Finished")
        case .failed: return String(localized: "Stopped with an error")
        }
    }
}

/// The agent's mark on its colour, with the chat's state in the corner.
struct AgentStateTile: View {
    let chat: AgentChatSnapshot
    var size: CGFloat = 40

    static func tint(_ state: AgentChatSnapshot.State) -> Color {
        switch state {
        case .needsYou: WidgetStyle.stateOnDark
        case .failed: WidgetStyle.danger
        case .working: .white.opacity(0.9)
        case .finished: WidgetStyle.quiet
        }
    }

    private var stateGlyph: String {
        switch chat.state {
        case .needsYou: "hand.raised.fill"
        case .failed: "exclamationmark"
        case .finished: "checkmark"
        case .working: "ellipsis"
        }
    }

    private var stateFill: Color {
        switch chat.state {
        case .needsYou: WidgetStyle.state
        case .failed: WidgetStyle.danger
        case .working, .finished: Color(white: 0.24)
        }
    }

    var body: some View {
        let brand = AgentBrand(chatSymbol: chat.symbol)
        ActivityBadge(symbol: brand.symbol, hue: brand.color, size: size)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: stateGlyph)
                    .font(.system(size: size * 0.2, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: size * 0.42, height: size * 0.42)
                    .background(stateFill, in: Circle())
                    .overlay(Circle().strokeBorder(WidgetStyle.backdrop, lineWidth: 1.5))
                    .offset(x: size * 0.12, y: size * 0.12)
            }
            .widgetAccentable(chat.state == .needsYou)
    }
}

/// The count line above the rows: how many are waiting and how many are working.
struct AgentsHeader: View {
    let waiting: Int
    let working: Int

    var body: some View {
        HStack(spacing: 8) {
            Text("Agents")
                .font(WidgetStyle.heading)
                .foregroundStyle(.white.opacity(0.5))
            Spacer(minLength: 0)
            if waiting > 0 {
                count(String(localized: "\(waiting) waiting"), color: WidgetStyle.stateOnDark)
            }
            if working > 0 {
                count(String(localized: "\(working) working"), color: .white.opacity(0.7))
            }
        }
    }

    private func count(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(color)
    }
}
