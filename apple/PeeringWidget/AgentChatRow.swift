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
                    Text(subtitle)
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

    private var subtitle: String {
        if isStale { return String(localized: "Open Peering to refresh") }
        switch chat.state {
        case .needsYou: return chat.activity.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "Waiting on you")
        case .working: return chat.activity ?? String(localized: "Working")
        case .finished: return String(localized: "Finished")
        case .failed: return String(localized: "Stopped with an error")
        }
    }
}

/// A chat's state as a tile: a blue wash and a raised hand while it waits, a progress ring while it works through a plan, a tick when done.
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

    private var glyph: String {
        switch chat.state {
        case .needsYou: "hand.raised.fill"
        case .failed: "exclamationmark.triangle.fill"
        case .finished: "checkmark"
        case .working: chat.symbol
        }
    }

    var body: some View {
        ZStack {
            if chat.state == .working, chat.planTotal > 0 {
                ProgressRing(done: chat.planDone, total: chat.planTotal, size: size, lineWidth: 3)
            } else {
                RoundedRectangle(cornerRadius: size * 0.286, style: .continuous)
                    .fill(chat.state == .needsYou ? WidgetStyle.state.opacity(0.28) : .white.opacity(0.1))
                    .frame(width: size, height: size)
            }
            Image(systemName: glyph)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(Self.tint(chat.state))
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
                pill(String(localized: "\(waiting) waiting"), color: WidgetStyle.stateOnDark, wash: WidgetStyle.state.opacity(0.25))
            }
            if working > 0 {
                pill(String(localized: "\(working) working"), color: .white.opacity(0.8), wash: .white.opacity(0.1))
            }
        }
    }

    private func pill(_ text: String, color: Color, wash: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(wash, in: Capsule())
    }
}
