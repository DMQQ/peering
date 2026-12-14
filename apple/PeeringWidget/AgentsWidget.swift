import SwiftUI
import WidgetKit

/// The agent chats on the Home and Lock Screens: which is waiting on you, which is busy, and how far through its plan.
///
/// A tap opens the chat. The app writes the list (see `AgentWidgetPublisher`), so the widget asks nothing.
struct AgentsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PeeringAgents", provider: AgentsProvider()) { entry in
            FamilyReader { family in
                AgentsEntryView(entry: entry, family: family)
                    .peeringWidgetContainer { WidgetBackdrop() }
            }
        }
        .configurationDisplayName("Agents")
        .description("See which chat is working, which is waiting on you, and the step it is on.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

/// A second entry ten minutes out so a list the app stopped refreshing (it was closed) reads as old rather than live.
private struct AgentsProvider: TimelineProvider {
    func placeholder(in context: Context) -> AgentsEntry {
        AgentsEntry(date: Date(), chats: [], updatedAt: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (AgentsEntry) -> Void) {
        completion(current(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AgentsEntry>) -> Void) {
        let now = Date()
        completion(Timeline(entries: [current(at: now), current(at: now.addingTimeInterval(600))], policy: .never))
    }

    private func current(at date: Date) -> AgentsEntry {
        let chats = SharedStore.agentChats
        return AgentsEntry(date: date, chats: chats, updatedAt: chats.map(\.updatedAt).max())
    }
}

struct AgentsEntry: TimelineEntry {
    let date: Date
    let chats: [AgentChatSnapshot]
    let updatedAt: Date?

    var waiting: Int { chats.filter { $0.state == .needsYou }.count }
    var working: Int { chats.filter { $0.state == .working }.count }
    var isStale: Bool { updatedAt.map { date.timeIntervalSince($0) > 600 } ?? false }
}

struct AgentsEntryView: View {
    let entry: AgentsEntry
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .systemMedium: medium
        case .accessoryRectangular: rectangular
        case .accessoryCircular: circular
        default: small
        }
    }

    // MARK: Home Screen

    private var small: some View {
        WidgetSmall(heading: header) {
            if let top = entry.chats.first {
                WidgetHero(
                    figure: top.title,
                    detail: detail(for: top),
                    detailColor: top.state == .working ? .white.opacity(0.6) : tint(for: top)
                )
            } else {
                emptyHero
            }
        }
        .widgetURL(entry.chats.first?.url ?? Self.openURL)
    }

    private var medium: some View {
        WidgetSplit(heading: header) {
            if entry.chats.isEmpty {
                emptyHero
            } else {
                WidgetHero(figure: "\(headlineCount)", figureSize: 44, detail: headlineWords)
            }
        } rows: {
            // Two rows: a third pushes the heading out of its place.
            ForEach(entry.chats.prefix(2)) { chat in
                Link(destination: chat.url) {
                    WidgetRow(
                        title: chat.title,
                        subtitle: detail(for: chat),
                        subtitleColor: chat.state == .needsYou || chat.state == .failed ? tint(for: chat) : .white.opacity(0.5),
                        dot: tint(for: chat)
                    )
                }
            }
        }
    }

    private var header: WidgetHeading {
        WidgetHeading(title: String(localized: "Agents"), systemImage: "sparkles")
    }

    private var headlineCount: Int {
        entry.waiting > 0 ? entry.waiting : (entry.working > 0 ? entry.working : entry.chats.count)
    }

    private var headlineWords: String {
        entry.waiting > 0 ? String(localized: "Waiting on you") : (entry.working > 0 ? String(localized: "Working") : String(localized: "Finished"))
    }

    private var emptyHero: some View {
        WidgetHero(figure: String(localized: "No chats"), detail: String(localized: "Start one from Mac terminals."))
    }

    private func detail(for chat: AgentChatSnapshot) -> String {
        chat.hasUnfinishedPlan && !entry.isStale ? planText(chat) : line(for: chat)
    }

    // MARK: Lock Screen

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: entry.waiting > 0 ? "hand.raised.fill" : "sparkles")
                Text(summary)
            }
            .font(.headline)
            if let top = entry.chats.first {
                Text(top.title)
                    .font(.caption)
                    .lineLimit(1)
                Text(top.hasUnfinishedPlan && !entry.isStale ? planText(top) : line(for: top))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text("No chats")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(entry.chats.first?.url ?? Self.openURL)
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: entry.waiting > 0 ? "hand.raised.fill" : "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                Text("\(entry.waiting > 0 ? entry.waiting : entry.chats.count)")
                    .font(.system(size: 17, weight: .bold).monospacedDigit())
            }
        }
        .widgetURL(entry.chats.first?.url ?? Self.openURL)
    }

    // MARK: Words

    private var summary: String {
        if entry.waiting > 0 { return String(localized: "\(entry.waiting) waiting on you") }
        if entry.working > 0 { return String(localized: "\(entry.working) working") }
        return entry.chats.isEmpty ? String(localized: "Agents") : String(localized: "\(entry.chats.count) ready")
    }

    private func line(for chat: AgentChatSnapshot) -> String {
        if entry.isStale { return String(localized: "Open Peering to refresh") }
        switch chat.state {
        case .needsYou: return String(localized: "Waiting on you")
        case .working: return chat.activity ?? String(localized: "Working")
        case .finished: return String(localized: "Finished")
        case .failed: return String(localized: "Stopped with an error")
        }
    }

    private func planText(_ chat: AgentChatSnapshot) -> String {
        guard let number = chat.planStepNumber else { return String(localized: "\(chat.planDone) of \(chat.planTotal) done") }
        return String(localized: "Step \(number) of \(chat.planTotal)") + (chat.planStep.map { " · " + $0 } ?? "")
    }

    private func tint(for chat: AgentChatSnapshot) -> Color {
        switch chat.state {
        case .needsYou: WidgetStyle.state
        case .failed: WidgetStyle.danger
        case .working: .white.opacity(0.9)
        case .finished: WidgetStyle.quiet
        }
    }

    /// With no chat to name, the tile opens the app on the last Mac, as the quick connect widget's does.
    private static let openURL = URL(string: "peering://connect") ?? URL(fileURLWithPath: "/")
}
