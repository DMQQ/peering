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
                action: ActivityCardAction(title: chat.state == .needsYou ? String(localized: "Review") : String(localized: "Open"), url: chat.url, isProminent: chat.state == .needsYou),
                statusSymbol: mark(chat),
                // A question waiting makes the plan beside it noise, and the Lock Screen caps the card's height.
                plan: chat.state == .needsYou ? nil : plan(chat),
                ask: chat.quote,
                hostID: chat.hostID,
                brand: AgentBrand(chatSymbol: chat.symbol)
            )
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
            // The whole card, not just its button: a tap anywhere lands in the chat, finished or not.
            .widgetURL(chat.url)
        } dynamicIsland: { context in
            let chat = context.state.resolvedChat
            return DynamicIsland {
                // The glyph alone on the left and the step count on the right: the sensor takes the middle of the top row, so a title put there was cut to "Claude Code ·…" with the rest of the island empty.
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: glyph(chat))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(markColor(chat))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let number = chat.planStepNumber, chat.planTotal > 0 {
                        Text("\(number)/\(chat.planTotal)")
                            .font(.title3.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
                // Full width, so the title and what the agent is doing have room to read.
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(chat.title)
                            .font(.headline)
                            .foregroundStyle(tone(chat).tint)
                            .lineLimit(1)
                        Text(status(context.state))
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.8))
                            .lineLimit(2)
                        if let ask = chat.quote {
                            Text(ask)
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(2)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(tone(chat).tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .padding(.top, 2)
                            if chat.state == .needsYou {
                            Link(destination: chat.url) {
                                Text("Review")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.black.opacity(0.85))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(tone(chat).tint, in: Capsule())
                            }
                            .padding(.top, 4)
                            }
                        } else if chat.hasUnfinishedPlan {
                            PlanSegments(done: chat.planDone, total: chat.planTotal)
                                .padding(.top, 2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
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
                        .foregroundStyle(tone(chat).tint)
                }
            } minimal: {
                Image(systemName: glyph(chat))
                    .foregroundStyle(markColor(chat))
            }
            .keylineTint(tone(chat).tint)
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

    private func glyph(_ chat: AgentChatSnapshot) -> String {
        chat.state == .needsYou ? "hand.raised.fill" : AgentBrand(chatSymbol: chat.symbol).symbol
    }

    /// The agent's own colour while it works; a state that wants a look takes over.
    private func markColor(_ chat: AgentChatSnapshot) -> Color {
        chat.state == .working ? AgentBrand(chatSymbol: chat.symbol).color : tone(chat).tint
    }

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
