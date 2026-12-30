import ActivityKit
import SwiftUI
import WidgetKit

/// A Peering session on the Lock Screen and in the Dynamic Island. The system renders the clock from `startedAt`, so it stays correct while the app is not running.
struct SessionLiveActivity: Widget {
    /// Where the Restore link goes: `peering://connect`, routed by `PeeringApp`'s `onOpenURL`.
    nonisolated static let restoreURL = URL(string: "peering://connect")!
    nonisolated static let endURL = URL(string: "peering://disconnect")!

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            let phase = context.state.phase
            let wallpaper = ActivityBackdrop.wallpaper(hostID: context.state.shownHostID)
            SessionActivityCard(
                name: context.state.shownHostName,
                status: statusText(for: context.state),
                tone: tone(for: phase),
                startedAt: context.state.startedAt,
                action: action(for: phase),
                work: phase == .active ? context.state.work ?? [] : [],
                wallpaper: wallpaper,
                frame: context.state.shownFrame
            )
            .padding(14)
            .background(SessionActivityCard.Background(wallpaper: wallpaper))
            .activityBackgroundTint(ActivityPaint.paper)
            .activitySystemActionForegroundColor(ActivityPaint.ink)
            // The whole card is the way back into the session.
            .widgetURL(Self.restoreURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    ActivityIslandContent(
                        symbol: "macbook",
                        tone: tone(for: context.state.phase),
                        name: context.state.shownHostName,
                        status: statusText(for: context.state),
                        startedAt: context.state.startedAt,
                        action: action(for: context.state.phase)
                    ) {
                        if let work = context.state.work, !work.isEmpty {
                            ActivityWorkList(work: work, limit: ActivityCard.workRows)
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: symbol(for: context.state.phase))
                    .foregroundStyle(tone(for: context.state.phase).tint)
            } compactTrailing: {
                // The compact slot is a few characters wide; the system's timer collapses to minutes for that reason.
                elapsed(context)
                    .frame(maxWidth: 46)
            } minimal: {
                // One glyph: here the glyph is the state, as the island has no room for a dot or a word.
                Image(systemName: symbol(for: context.state.phase))
                    .foregroundStyle(tone(for: context.state.phase).tint)
            }
            .keylineTint(tone(for: context.state.phase).tint)
        }
    }
}

/// The elapsed duration, or nothing before the session is up (a started clock would say something untrue).
@ViewBuilder
private func elapsed(_ context: ActivityViewContext<SessionActivityAttributes>) -> some View {
    if let started = context.state.startedAt {
        Text(started, style: .timer)
            .font(.system(.body).monospacedDigit())
            .foregroundStyle(tone(for: context.state.phase).tint)
            // A `.timer` draws at the leading edge whatever its frame, see ``ActivityCard``.
            .multilineTextAlignment(.trailing)
    }
}

/// The state in words, with the transport and the count folded into the sentence; the count goes last because it may be cut short.
private func statusText(for state: SessionActivityAttributes.ContentState) -> String {
    let phase: String
    switch state.phase {
    case .pending: phase = String(localized: "Waiting for the Mac")
    case .active:
        switch state.path {
        case .lan: phase = String(localized: "Connected via LAN")
        case .relay: phase = String(localized: "Connected via Relay")
        case .direct: phase = String(localized: "Connected directly")
        case nil: phase = String(localized: "Connected")
        }
    case .reconnecting:
        switch state.path {
        case .lan: phase = String(localized: "Reconnecting via LAN…")
        case .relay: phase = String(localized: "Reconnecting via Relay…")
        case .direct: phase = String(localized: "Reconnecting directly…")
        case nil: phase = String(localized: "Reconnecting…")
        }
    case .dropped: phase = String(localized: "Connection dropped")
    case .paused: phase = String(localized: "Paused · your Mac is still running")
    }
    guard let count = state.sessionCount, count > 1 else { return phase }
    return String(localized: "\(phase) · \(count) Macs")
}

private func tone(for phase: SessionActivityAttributes.Phase) -> ActivityTone {
    switch phase {
    case .pending, .reconnecting, .paused: return .pending
    case .active: return .live
    case .dropped: return .lost
    }
}

/// The way back in when the session was lost, otherwise the way out; a dropped card has no End.
private func action(for phase: SessionActivityAttributes.Phase) -> ActivityCardAction {
    phase == .dropped || phase == .paused
        ? ActivityCardAction(title: String(localized: "Restore"), url: SessionLiveActivity.restoreURL, systemImage: "arrow.clockwise", isProminent: true)
        : ActivityCardAction(title: String(localized: "End"), url: SessionLiveActivity.endURL, isEnding: true)
}

/// The phase as a glyph, the island's mark.
private func symbol(for phase: SessionActivityAttributes.Phase) -> String {
    switch phase {
    case .pending: return "hourglass"
    case .active: return "display"
    case .reconnecting: return "arrow.clockwise"
    case .dropped: return "wifi.slash"
    case .paused: return "pause.circle"
    }
}
