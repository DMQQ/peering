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
                tone: context.state.phase == .live ? .live : .pending,
                name: context.state.serverName,
                status: statusText(for: context.state),
                startedAt: context.state.startedAt,
                action: ActivityCardAction(title: actionTitle(for: context.state), url: Self.endURL),
                facts: facts(for: context.state)
            )
            .activityBackgroundTint((context.state.phase == .live ? ActivityTone.live : .pending).cardTint)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.state.serverName, systemImage: "terminal")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    terminalElapsed(context)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(statusText(for: context.state))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Link(destination: Self.endURL) {
                            Text(actionTitle(for: context.state))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.85))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 4)
                                .background(.white.opacity(0.15), in: Capsule())
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            } compactLeading: {
                Image(systemName: "terminal")
            } compactTrailing: {
                terminalElapsed(context)
                    .frame(maxWidth: 46)
            } minimal: {
                Image(systemName: "terminal")
            }
            .keylineTint(.white)
        }
    }
}

@ViewBuilder
private func terminalElapsed(_ context: ActivityViewContext<TerminalActivityAttributes>) -> some View {
    if let started = context.state.startedAt {
        Text(started, style: .timer)
            .font(.title3.monospacedDigit())
            .foregroundStyle(.white.opacity(0.75))
            // A `.timer` draws at the leading edge whatever its frame, see ``ActivityCard``.
            .multilineTextAlignment(.trailing)
    }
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
