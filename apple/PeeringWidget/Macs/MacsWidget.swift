import SwiftUI
import WidgetKit

/// The paired Macs, most recent first, each with a link that opens Peering connecting to it.
/// A widget cannot hold a session, so every action opens the app.
struct MacsWidget: Widget {
    var body: some WidgetConfiguration {
        // The kind predates this design; keeping it keeps widgets people already placed.
        StaticConfiguration(kind: PeeringWidgetKind.macs.rawValue, provider: MacsProvider()) { entry in
            FamilyReader { family in
                MacsWidgetView(entry: entry, family: family)
                    .peeringWidgetContainer { MacsWidgetView.Background(entry: entry, family: family) }
            }
        }
        .configurationDisplayName("Your Macs")
        .description("See your Macs and connect to one in a tap.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct MacsEntry: TimelineEntry {
    struct Row: Identifiable {
        let mac: SharedStore.KnownMac
        let status: MacWidgetStatus
        var wallpaper: CGImage?
        /// When the open session became ready; nil while none is open or it is reconnecting.
        var liveSince: Date?
        var livePath: String?
        /// Agent chats on this Mac waiting on the person and busy, so the widget can say so beside the Mac.
        var waitingChats = 0
        var workingChats = 0
        var id: String { mac.id }
    }

    let date: Date
    let rows: [Row]

    static func current(at date: Date = Date()) -> MacsEntry {
        let connected = Set(SharedStore.connectedMacIDs)
        let active = SharedStore.activeMacID
        let since = SharedStore.connectedSince
        let paths = SharedStore.connectedPaths
        // Past the rows a large widget shows, a wallpaper is never drawn; past the first, only small.
        let chats = SharedStore.agentChats
        let rows = SharedStore.knownMacs.enumerated().map { index, mac in
            Row(
                mac: mac,
                status: MacWidgetStatus(mac: mac, connectedIDs: connected, activeID: active),
                wallpaper: index < 6 ? WidgetWallpaper.image(hostID: mac.id, maxPixels: index == 0 ? WidgetWallpaper.maxPixels : 200) : nil,
                liveSince: since[mac.id],
                livePath: paths[mac.id],
                waitingChats: chats.filter { $0.hostID == mac.id && $0.state == .needsYou }.count,
                workingChats: chats.filter { $0.hostID == mac.id && $0.state == .working }.count
            )
        }
        return MacsEntry(date: date, rows: rows)
    }
}

/// The app reloads on every change; the periodic refresh only keeps "5 minutes ago" honest.
private struct MacsProvider: TimelineProvider {
    func placeholder(in context: Context) -> MacsEntry {
        let mac = SharedStore.KnownMac(id: "placeholder", name: String(localized: "Your Mac"), lastConnected: Date())
        return MacsEntry(date: Date(), rows: [.init(mac: mac, status: .lastConnected(Date()))])
    }

    func getSnapshot(in context: Context, completion: @escaping (MacsEntry) -> Void) {
        completion(context.isPreview && SharedStore.knownMacs.isEmpty ? placeholder(in: context) : .current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MacsEntry>) -> Void) {
        completion(Timeline(entries: [.current()], policy: .after(Date().addingTimeInterval(15 * 60))))
    }
}

/// What the button beside a Mac does: open it, unlock it, or wake it, as `URLCommandRouter` reads the links.
struct MacWidgetAction {
    let title: String
    let symbol: String
    let url: URL

    init(status: MacWidgetStatus, id: String) {
        switch status {
        case .inUse, .connected:
            self.init(String(localized: "Open"), symbol: "arrow.right", url: MacsWidgetLink.make("connect", ("id", id)))
        case .locked:
            self.init(String(localized: "Unlock"), symbol: "lock.open.fill", url: MacsWidgetLink.make("unlock", ("host", id)))
        case .offline where WakeOnLANAccess.isGranted:
            self.init(String(localized: "Wake"), symbol: "power", url: MacsWidgetLink.make("wake", ("host", id)))
        case .offline, .lastConnected, .neverConnected:
            self.init(String(localized: "Connect"), symbol: "arrow.right", url: MacsWidgetLink.make("connect", ("id", id)))
        }
    }

    private init(_ title: String, symbol: String, url: URL) {
        self.title = title
        self.symbol = symbol
        self.url = url
    }
}

enum MacsWidgetLink {
    /// With an id it connects to that Mac, without one to the Mac used last.
    static func connect(_ id: String?) -> URL {
        id.map { make("connect", ("id", $0)) } ?? make("connect", nil)
    }

    static func make(_ command: String, _ item: (name: String, value: String)?) -> URL {
        var components = URLComponents()
        components.scheme = "peering"
        components.host = command
        if let item {
            components.queryItems = [URLQueryItem(name: item.name, value: item.value)]
        }
        // `!` in a widget crashes the home screen, and the components are literals.
        return components.url ?? URL(fileURLWithPath: "/")
    }
}
