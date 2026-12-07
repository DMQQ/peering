import SwiftUI
import WidgetKit

/// The paired Macs, most recent first, each with a link that opens Peering connecting to it.
/// A widget cannot hold a session, so every action opens the app.
struct MacsWidget: Widget {
    var body: some WidgetConfiguration {
        // The kind predates this design; keeping it keeps widgets people already placed.
        StaticConfiguration(kind: "PeeringQuickConnect", provider: MacsProvider()) { entry in
            MacsWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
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
        var id: String { mac.id }
    }

    let date: Date
    let rows: [Row]

    static func current(at date: Date = Date()) -> MacsEntry {
        let connected = Set(SharedStore.connectedMacIDs)
        let active = SharedStore.activeMacID
        let rows = SharedStore.knownMacs.map {
            Row(mac: $0, status: MacWidgetStatus(mac: $0, connectedIDs: connected, activeID: active))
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
        case .offline:
            self.init(String(localized: "Wake"), symbol: "power", url: MacsWidgetLink.make("wake", ("host", id)))
        case .lastConnected, .neverConnected:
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
