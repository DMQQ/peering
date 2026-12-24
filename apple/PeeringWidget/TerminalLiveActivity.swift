import ActivityKit
import SwiftUI
import WidgetKit

/// A Peering SSH session on the Lock Screen and in the Dynamic Island.
///
/// Same card as the Mac session's; see ``ActivityCard``.
struct TerminalLiveActivity: Widget {
    static let endURL = URL(string: "peering://end-shells")!

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TerminalActivityAttributes.self) { context in
            ActivityCard(
                symbol: "terminal",
                tone: tone(for: context.state.phase),
                name: context.state.serverName,
                status: statusText(for: context.state),
                startedAt: context.state.startedAt,
                action: ActivityCardAction(title: actionTitle(for: context.state), url: Self.endURL, isEnding: true),
                facts: facts(for: context.state)
            )
            .activityBackgroundTint(ActivityPaint.paper)
            .activitySystemActionForegroundColor(ActivityPaint.ink)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    ActivityIslandContent(
                        symbol: "terminal",
                        hue: tone(for: context.state.phase).tint,
                        tone: tone(for: context.state.phase),
                        name: context.state.serverName,
                        status: statusText(for: context.state),
                        startedAt: context.state.startedAt,
                        action: ActivityCardAction(title: actionTitle(for: context.state), url: Self.endURL, isEnding: true)
                    ) {}
                }
            } compactLeading: {
                Image(systemName: "terminal")
                    .foregroundStyle(tone(for: context.state.phase).tint)
            } compactTrailing: {
                terminalElapsed(context)
                    .frame(maxWidth: 46)
            } minimal: {
                Image(systemName: "terminal")
                    .foregroundStyle(tone(for: context.state.phase).tint)
            }
            .keylineTint(tone(for: context.state.phase).tint)
        }
    }
}

@ViewBuilder
private func terminalElapsed(_ context: ActivityViewContext<TerminalActivityAttributes>) -> some View {
    if let started = context.state.startedAt {
        Text(started, style: .timer)
            .font(.system(.body, design: .rounded).weight(.bold).monospacedDigit())
            .foregroundStyle(tone(for: context.state.phase).tint)
            // A `.timer` draws at the leading edge whatever its frame, see ``ActivityCard``.
            .multilineTextAlignment(.trailing)
    }
}

private func tone(for phase: TerminalActivityAttributes.Phase) -> ActivityTone {
    phase == .live ? .live : .pending
}

/// The state, with the shell count folded in when there is more than one.
/// One shell says nothing; the count goes last so the state survives a narrow card.
private func statusText(for state: TerminalActivityAttributes.ContentState) -> String {
    let phase = state.phase == .live ? String(localized: "Connected") : String(localized: "Connecting…")
    return state.shellCount > 1 ? String(localized: "\(phase) · \(state.shellCount) shells") : phase
}

/// Ending one shell is ending this card; ending three is ending the session it stands for, and the
/// button says which one it is about to do.
private func actionTitle(for state: TerminalActivityAttributes.ContentState) -> String {
    state.shellCount > 1 ? String(localized: "End all") : String(localized: "End")
}

/// What the card has room for: how many shells are open, and since when.
private func facts(for state: TerminalActivityAttributes.ContentState) -> [ActivityFact] {
    var facts = [
        ActivityFact(id: "shells", symbol: "terminal", label: String(localized: "Shells"), value: .text("\(state.shellCount)")),
    ]
    if let started = state.startedAt {
        facts.append(ActivityFact(id: "since", symbol: "clock", label: String(localized: "Started"), value: .since(started)))
    }
    return facts
}
