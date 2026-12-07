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

enum MacsWidgetLink {
    /// Handled by `URLCommandRouter`: with an id it connects to that Mac, without one to the Mac used last.
    static func connect(_ id: String?) -> URL {
        var components = URLComponents()
        components.scheme = "peering"
        components.host = "connect"
        if let id {
            components.queryItems = [URLQueryItem(name: "id", value: id)]
        }
        // `!` in a widget crashes the home screen, and the components are literals.
        return components.url ?? URL(fileURLWithPath: "/")
    }
}
