import ActivityKit
import SwiftUI
import WidgetKit

/// The agent chat that matters most, on the Lock Screen and in the Dynamic Island: the one waiting on you, else the busiest, else the latest to finish.
///
/// Same card as the sessions'; see ``ActivityCard``. The plan sits under it when the agent made one.
struct AgentChatLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AgentChatActivityAttributes.self) { context in
            let chat = context.state.resolvedChat
            ActivityCard(
                symbol: chat.symbol,
                tone: tone(chat),
                name: chat.title,
                status: status(context.state),
                action: action(chat),
                // A question waiting makes the plan beside it noise, and the Lock Screen caps the card's height.
                plan: chat.state == .needsYou ? nil : plan(chat),
                ask: chat.quote,
                hostID: chat.hostID,
                brand: AgentBrand(chatSymbol: chat.symbol)
            )
            .activityBackgroundTint(ActivityPaint.paper)
            .activitySystemActionForegroundColor(ActivityPaint.ink)
            // The whole card, not just its button: a tap anywhere lands in the chat, finished or not.
            .widgetURL(chat.url)
        } dynamicIsland: { context in
            let chat = context.state.resolvedChat
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    ActivityIslandContent(
                        symbol: glyph(chat),
                        hue: markColor(chat),
                        badge: AgentBrand(chatSymbol: chat.symbol).color,
                        tone: tone(chat),
                        name: chat.title,
                        status: status(context.state),
                        figure: figure(chat),
                        action: action(chat)
                    ) {
                        if let ask = chat.quote {
                            ActivityAsk(text: ask, fill: ActivityPaint.wash)
                        } else if chat.hasUnfinishedPlan {
                            PlanSegments(done: chat.planDone, total: chat.planTotal, current: markColor(chat), filled: markColor(chat))
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: glyph(chat))
                    .foregroundStyle(markColor(chat))
            } compactTrailing: {
                if chat.state == .needsYou {
                    Text("\(context.state.waiting)")
                        .font(.caption.monospacedDigit())
                } else if let number = chat.planStepNumber, chat.planTotal > 0 {
                    Text("\(number)/\(chat.planTotal)")
                        .font(.caption.monospacedDigit())
                } else {
                    Image(systemName: mark(chat))
                        .foregroundStyle(markColor(chat))
                }
            } minimal: {
                Image(systemName: glyph(chat))
                    .foregroundStyle(markColor(chat))
            }
            .keylineTint(markColor(chat))
            .widgetURL(chat.url)
        }
    }

    private func tone(_ chat: AgentChatSnapshot) -> ActivityTone {
        switch chat.state {
        case .needsYou: .pending
        case .working: .live
        case .finished: .finished
        case .failed: .lost
        }
    }

    private func mark(_ chat: AgentChatSnapshot) -> String {
        switch chat.state {
        case .needsYou: "hand.raised.fill"
        case .working: "ellipsis"
        case .finished: "checkmark.circle.fill"
        case .failed: "exclamationmark.triangle.fill"
        }
    }

    private func action(_ chat: AgentChatSnapshot) -> ActivityCardAction {
        let waiting = chat.state == .needsYou
        return ActivityCardAction(title: waiting ? String(localized: "Review") : String(localized: "Open"), url: chat.url, isProminent: waiting)
    }

    private func figure(_ chat: AgentChatSnapshot) -> String? {
        guard let number = chat.planStepNumber, chat.planTotal > 0 else { return nil }
        return "\(number)/\(chat.planTotal)"
    }

    private func glyph(_ chat: AgentChatSnapshot) -> String {
        chat.state == .needsYou ? "hand.raised.fill" : AgentBrand(chatSymbol: chat.symbol).symbol
    }

    private func markColor(_ chat: AgentChatSnapshot) -> Color { tone(chat).tint }

    private func status(_ state: AgentChatActivityAttributes.ContentState) -> String {
        let chat = state.chat
        let base: String
        switch chat.state {
        case .needsYou: base = String(localized: "Waiting on you")
        case .working: base = chat.activity ?? String(localized: "Working")
        case .finished: base = chat.activity ?? String(localized: "Finished")
        case .failed: base = String(localized: "Stopped with an error")
        }
        let others = state.waiting + state.working - 1
        return others > 0 ? String(localized: "\(base) · +\(others) more") : base
    }

    private func plan(_ chat: AgentChatSnapshot) -> ActivityCardPlan? {
        guard chat.hasUnfinishedPlan else { return nil }
        return ActivityCardPlan(done: chat.planDone, total: chat.planTotal, stepNumber: chat.planStepNumber, step: chat.planStep)
    }
}
