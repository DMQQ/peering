import SwiftUI
import WidgetKit

/// Only the chats waiting on an answer, on the Home and Lock Screens, each a link into the question.
struct ApprovalsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PeeringWidgetKind.approvals.rawValue, provider: ApprovalsProvider()) { entry in
            FamilyReader { family in
                ApprovalsView(entry: entry, family: family)
                    .peeringWidgetContainer { WidgetBackdrop() }
            }
        }
        .configurationDisplayName("Waiting on you")
        .description("The agent chats that are asking for an answer.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

private struct ApprovalsProvider: TimelineProvider {
    func placeholder(in context: Context) -> ApprovalsEntry { ApprovalsEntry(date: Date(), waiting: []) }

    func getSnapshot(in context: Context, completion: @escaping (ApprovalsEntry) -> Void) {
        completion(current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ApprovalsEntry>) -> Void) {
        completion(Timeline(entries: [current()], policy: .never))
    }

    private func current() -> ApprovalsEntry {
        ApprovalsEntry(date: Date(), waiting: AgentChatSnapshot.ordered(SharedStore.agentChats).filter { $0.state == .needsYou })
    }
}

struct ApprovalsEntry: TimelineEntry {
    let date: Date
    let waiting: [AgentChatSnapshot]
}

struct ApprovalsView: View {
    let entry: ApprovalsEntry
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryInline: inline
        case .accessoryRectangular: rectangular
        case .systemMedium: list(limit: 2, showsActivity: false)
        case .systemLarge: list(limit: 4, showsActivity: true)
        default: small
        }
    }

    private var inline: some View {
        Text(summary)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(summary)
                .font(.headline)
            if let top = entry.waiting.first {
                Text(top.title).font(.caption).lineLimit(1).privacySensitive()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(entry.waiting.first?.url)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                WidgetDot(color: WidgetStyle.stateOnDark)
                Text(summary)
                    .font(WidgetStyle.heading)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            if let top = entry.waiting.first {
                VStack(alignment: .leading, spacing: 3) {
                    Text(top.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    if let activity = top.activity, !activity.isEmpty {
                        Text(activity)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(2)
                    }
                }
                .privacySensitive()
                Spacer(minLength: 0)
                WidgetActionLabel(title: String(localized: "Answer"), systemImage: "arrow.up.right")
            } else {
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(entry.waiting.first?.url)
    }

    private func list(limit: Int, showsActivity: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                WidgetDot(color: WidgetStyle.stateOnDark)
                Text(summary)
                    .font(WidgetStyle.heading)
                    .foregroundStyle(.white.opacity(0.6))
                Spacer(minLength: 0)
            }
            if entry.waiting.isEmpty {
                Text("Questions from your agents show up here.")
                    .font(WidgetStyle.detail)
                    .foregroundStyle(.white.opacity(0.55))
            } else {
                ForEach(entry.waiting.prefix(limit)) { chat in
                    WaitingChatRow(chat: chat, macName: waitingChatMacName(chat), showsActivity: showsActivity)
                }
                if entry.waiting.count > limit {
                    Text(verbatim: "+\(entry.waiting.count - limit)")
                        .font(WidgetStyle.detail)
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var summary: String {
        entry.waiting.isEmpty ? String(localized: "Nothing waiting") : String(localized: "\(entry.waiting.count) waiting on you")
    }
}
