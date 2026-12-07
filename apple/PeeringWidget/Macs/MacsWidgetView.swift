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
            MacIcon(size: 22)
            Spacer(minLength: 6)
            Text(row.mac.name)
                .font(.headline)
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
            HStack(alignment: .center, spacing: 12) {
                MacIcon(size: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(first.mac.name)
                        .font(.headline)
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

    /// Past these the rows shrink below a comfortable tap.
    private var otherRowLimit: Int { family == .systemLarge ? 6 : 2 }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 6) {
            MacIcon(size: 22)
            Spacer(minLength: 0)
            Text("No Mac yet")
                .font(.headline)
            Text("Pair a Mac in Peering and it appears here.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(MacsWidgetLink.connect(nil))
    }
}

/// No Mac model reaches the phone, so every Mac draws the same desktop.
private struct MacIcon: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "desktopcomputer")
            .font(.system(size: size, weight: .regular))
            .foregroundStyle(.primary)
            .widgetAccentable()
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
            Text(action.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 34)
                .background(.fill.secondary, in: Capsule())
        }
        .foregroundStyle(.primary)
    }
}

private struct MacCompactRow: View {
    let row: MacsEntry.Row

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "desktopcomputer")
                .font(.system(size: 15))
                .frame(width: 22)
                .widgetAccentable()
            VStack(alignment: .leading, spacing: 1) {
                Text(row.mac.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                MacStatusLine(status: row.status, font: .caption2)
            }
            Spacer(minLength: 8)
            let action = MacWidgetAction(status: row.status, id: row.mac.id)
            Link(destination: action.url) {
                Image(systemName: action.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .background(.fill.secondary, in: Circle())
                    .accessibilityLabel(Text(verbatim: "\(action.title), \(row.mac.name)"))
            }
            .foregroundStyle(.primary)
        }
    }
}
