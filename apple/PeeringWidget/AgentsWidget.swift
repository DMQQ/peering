import SwiftUI
import WidgetKit

/// The agent chats on the Home and Lock Screens: which is waiting on you, which is busy, and how far through its plan.
///
/// A tap opens the chat. The app writes the list (see `AgentWidgetPublisher`), so the widget asks nothing.
struct AgentsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PeeringWidgetKind.agents.rawValue, provider: AgentsProvider()) { entry in
            FamilyReader { family in
                AgentsEntryView(entry: entry, family: family)
                    .peeringWidgetContainer { WallpaperBackdrop(wallpaper: entry.wallpaper, style: .ambient) }
            }
        }
        .configurationDisplayName("Agents")
        .description("See which chat is working, which is waiting on you, and the step it is on.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular])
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
        let wallpaper = chats.first?.hostID.flatMap { WidgetWallpaper.image(hostID: $0, maxPixels: 400) }
        return AgentsEntry(date: date, chats: chats, updatedAt: chats.map(\.updatedAt).max(), wallpaper: wallpaper)
    }
}

struct AgentsEntry: TimelineEntry {
    let date: Date
    let chats: [AgentChatSnapshot]
    let updatedAt: Date?
    /// Of the Mac the first chat runs on.
    var wallpaper: CGImage?

    var waiting: Int { chats.filter { $0.state == .needsYou }.count }
    var working: Int { chats.filter { $0.state == .working }.count }
    var isStale: Bool { updatedAt.map { date.timeIntervalSince($0) > 600 } ?? false }
}

struct AgentsEntryView: View {
    let entry: AgentsEntry
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .systemMedium:
            if entry.chats.count == 1, let chat = entry.chats.first {
                AgentHero(chat: chat, isStale: entry.isStale).widgetURL(chat.url)
            } else {
                list(limit: 2)
            }
        case .systemLarge: list(limit: 4)
        case .accessoryRectangular: rectangular
        case .accessoryCircular: circular
        default: small
        }
    }

    // MARK: Home Screen

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let top = entry.chats.first {
                HStack(alignment: .top) {
                    AgentStateTile(chat: top, size: 38)
                    Spacer(minLength: 0)
                    if entry.chats.count > 1 {
                        Text(verbatim: "+\(entry.chats.count - 1)")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.6))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.1), in: Capsule())
                    }
                }
                Spacer(minLength: 6)
                Text(top.title)
                    .font(WidgetStyle.display(17))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .privacySensitive()
                Text(detail(for: top))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(top.state == .working ? .white.opacity(0.6) : tint(for: top))
                    .lineLimit(2)
                    .padding(.top, 2)
                if top.hasUnfinishedPlan, !entry.isStale {
                    PlanSegments(done: top.planDone, total: top.planTotal, current: tint(for: top))
                        .padding(.top, 8)
                }
            } else {
                emptyHero
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(entry.chats.first?.url ?? Self.openURL)
    }

    /// A header with the counts, then a row for each chat with the step it is on and, for one waiting, an Answer button.
    private func list(limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if entry.chats.isEmpty {
                emptyHero
            } else {
                AgentsHeader(waiting: entry.waiting, working: entry.working)
                ForEach(entry.chats.prefix(limit)) { chat in
                    AgentChatRow(chat: chat, isStale: entry.isStale)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var emptyHero: some View {
        WidgetHero(figure: String(localized: "No chats"), detail: String(localized: "Start one from Mac terminals."))
    }

    private func detail(for chat: AgentChatSnapshot) -> String {
        chat.hasUnfinishedPlan && !entry.isStale ? planText(chat) : chat.line(isStale: entry.isStale)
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
                Text(top.hasUnfinishedPlan && !entry.isStale ? planText(top) : top.line(isStale: entry.isStale))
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

    private func planText(_ chat: AgentChatSnapshot) -> String {
        guard let number = chat.planStepNumber else { return String(localized: "\(chat.planDone) of \(chat.planTotal) done") }
        return String(localized: "Step \(number) of \(chat.planTotal)") + (chat.planStep.map { " · " + $0 } ?? "")
    }

    private func tint(for chat: AgentChatSnapshot) -> Color {
        switch chat.state {
        case .needsYou: WidgetStyle.stateOnDark
        case .failed: WidgetStyle.danger
        case .working: .white.opacity(0.9)
        case .finished: WidgetStyle.quiet
        }
    }

    /// With no chat to name, the tile opens the app on the last Mac, as the quick connect widget's does.
    private static let openURL = URL(string: "peering://connect") ?? URL(fileURLWithPath: "/")
}
