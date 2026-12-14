import SwiftUI
import WidgetKit

/// Only the chats waiting on an answer, on the Home and Lock Screens, each a link into the question.
struct ApprovalsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PeeringApprovals", provider: ApprovalsProvider()) { entry in
            FamilyReader { family in
                ApprovalsView(entry: entry, family: family)
                    .peeringWidgetContainer { WidgetBackdrop() }
            }
        }
        .configurationDisplayName("Waiting on you")
        .description("The agent chats that are asking for an answer.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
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
        case .systemMedium: medium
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
        WidgetSmall(heading: heading) {
            WidgetHero(
                figure: "\(entry.waiting.count)",
                figureSize: 44,
                detail: entry.waiting.first?.title ?? String(localized: "Nothing waiting")
            )
            .privacySensitive()
        }
        .widgetURL(entry.waiting.first?.url)
    }

    private var medium: some View {
        WidgetSplit(heading: heading) {
            WidgetHero(
                figure: "\(entry.waiting.count)",
                figureSize: 44,
                detail: entry.waiting.isEmpty ? String(localized: "Nothing waiting") : String(localized: "Waiting on you")
            )
        } rows: {
            if entry.waiting.isEmpty {
                Text("Questions from your agents show up here.")
                    .font(WidgetStyle.detail)
                    .foregroundStyle(.white.opacity(0.55))
            } else {
                ForEach(entry.waiting.prefix(2)) { chat in
                    Link(destination: chat.url) {
                        WidgetRow(title: chat.title, subtitle: chat.folder, dot: WidgetStyle.state, isPrivate: true)
                    }
                }
            }
        }
    }

    private var heading: WidgetHeading {
        WidgetHeading(title: String(localized: "Waiting on you"), systemImage: "bell.badge.fill")
    }

    private var summary: String {
        entry.waiting.isEmpty ? String(localized: "Nothing waiting") : String(localized: "\(entry.waiting.count) waiting on you")
    }
}
