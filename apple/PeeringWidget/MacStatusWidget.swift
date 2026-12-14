import SwiftUI
import WidgetKit

/// Which of your Macs this phone has open right now, so a glance says whether a session is up.
struct MacStatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PeeringMacStatus", provider: MacStatusProvider()) { entry in
            FamilyReader { family in
                MacStatusView(entry: entry, family: family)
                    .peeringWidgetContainer { WidgetBackdrop() }
            }
        }
        .configurationDisplayName("Mac status")
        .description("Shows whether your Macs are connected.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

struct MacStatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> MacStatusEntry { MacStatusEntry(date: Date(), macs: [], connected: [], wallpaper: nil) }

    func getSnapshot(in context: Context, completion: @escaping (MacStatusEntry) -> Void) { completion(current()) }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MacStatusEntry>) -> Void) {
        completion(Timeline(entries: [current()], policy: .never))
    }

    private func current() -> MacStatusEntry {
        let macs = SharedStore.knownMacs
        let connected = Set(SharedStore.connectedMacIDs)
        let shown = macs.first { connected.contains($0.id) } ?? macs.first
        return MacStatusEntry(date: Date(), macs: macs, connected: connected, wallpaper: shown.flatMap { WidgetWallpaper.image(hostID: $0.id, maxPixels: 400) })
    }
}

struct MacStatusEntry: TimelineEntry {
    let date: Date
    let macs: [SharedStore.KnownMac]
    let connected: Set<String>
    /// The wallpaper of the Mac the widget names: the connected one, or else the one used last.
    let wallpaper: CGImage?

    var connectedMacs: [SharedStore.KnownMac] { macs.filter { connected.contains($0.id) } }
}

struct MacStatusView: View {
    let entry: MacStatusEntry
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: entry.connectedMacs.isEmpty ? "macbook.slash" : "macbook")
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(headline).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            WidgetSmall(heading: WidgetHeading(title: String(localized: "Mac"), systemImage: "macbook")) {
                WidgetHero(figure: headline, figureSize: 22, detail: detail)
            }
            .widgetURL(URL(string: "peering://connect"))
        }
    }

    private var headline: String {
        entry.connectedMacs.isEmpty ? String(localized: "Not connected") : String(localized: "Connected")
    }

    private var detail: String {
        if let first = entry.connectedMacs.first {
            entry.connectedMacs.count > 1 ? String(localized: "\(first.name) and \(entry.connectedMacs.count - 1) more") : first.name
        } else {
            entry.macs.first?.name ?? String(localized: "No Mac paired")
        }
    }
}
