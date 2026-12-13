import SwiftUI
import WidgetKit

struct MacsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MacsEntry

    var body: some View {
        if let first = entry.rows.first {
            switch family {
            case .systemSmall: small(first)
            default: list(first)
            }
        } else {
            empty
        }
    }

    private func small(_ row: MacsEntry.Row) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            Spacer(minLength: 6)
            Text(row.mac.name)
                .font(WidgetStyle.lead)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            MacStatusDetail(status: row.status)
                .padding(.top, 2)
            Spacer(minLength: 8)
            MacActionCapsule(row: row, fullWidth: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func list(_ first: MacsEntry.Row) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
                .padding(.bottom, 8)
            HStack(alignment: .center, spacing: 10) {
                WidgetIconTile(systemImage: "desktopcomputer")
                VStack(alignment: .leading, spacing: 2) {
                    Text(first.mac.name)
                        .font(WidgetStyle.rowTitle)
                        .lineLimit(1)
                    MacStatusDetail(status: first.status)
                }
                Spacer(minLength: 8)
                MacActionCapsule(row: first, fullWidth: false)
            }
            let others = entry.rows.dropFirst().prefix(otherRowLimit)
            if !others.isEmpty {
                Divider().padding(.vertical, 10)
                VStack(spacing: 8) {
                    ForEach(others) { MacCompactRow(row: $0) }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var heading: some View {
        WidgetHeading(title: String(localized: "Your Macs"), systemImage: "desktopcomputer")
    }

    /// Past these the rows shrink below a comfortable tap.
    private var otherRowLimit: Int { family == .systemLarge ? 6 : 2 }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 6) {
            heading
            Spacer(minLength: 0)
            Text("No Mac yet")
                .font(WidgetStyle.lead)
            Text("Pair a Mac in Peering and it appears here.")
                .font(WidgetStyle.detail)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(MacsWidgetLink.connect(nil))
    }
}

/// Status on one line and its time on the next, for the narrow places.
private struct MacStatusDetail: View {
    let status: MacWidgetStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                MacStatusGlyph(status: status)
                Text(status.label)
            }
            .foregroundStyle(.secondary)
            if let date = status.date {
                Text(date, format: .relative(presentation: .named))
                    .foregroundStyle(.tertiary)
            }
        }
        .font(.caption)
        .lineLimit(1)
    }
}

private struct MacActionCapsule: View {
    let row: MacsEntry.Row
    let fullWidth: Bool

    var body: some View {
        let action = MacWidgetAction(status: row.status, id: row.mac.id)
        Link(destination: action.url) {
            WidgetActionLabel(title: action.title, systemImage: action.symbol, fullWidth: fullWidth)
        }
    }
}

private struct MacCompactRow: View {
    let row: MacsEntry.Row

    var body: some View {
        HStack(spacing: 10) {
            WidgetIconTile(systemImage: "desktopcomputer")
            VStack(alignment: .leading, spacing: 1) {
                Text(row.mac.name)
                    .font(WidgetStyle.rowTitle)
                    .lineLimit(1)
                MacStatusLine(status: row.status, font: WidgetStyle.detail)
            }
            Spacer(minLength: 8)
            let action = MacWidgetAction(status: row.status, id: row.mac.id)
            Link(destination: action.url) {
                WidgetActionLabel(title: "\(action.title), \(row.mac.name)", systemImage: action.symbol, compact: true)
            }
        }
    }
}
