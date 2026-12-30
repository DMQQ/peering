import SwiftUI
import WidgetKit

/// Your Macs as themselves: the small widget is the Mac's wallpaper, the larger ones draw the Mac showing it.
struct MacsWidgetView: View {
    let entry: MacsEntry
    let family: WidgetFamily

    var body: some View {
        if let first = entry.rows.first {
            switch family {
            case .systemSmall: small(first)
            case .systemLarge: large(first)
            default: medium(first)
            }
        } else {
            empty
        }
    }

    struct Background: View {
        let entry: MacsEntry
        let family: WidgetFamily

        var body: some View {
            if let first = entry.rows.first {
                WallpaperBackdrop(
                    wallpaper: first.wallpaper,
                    style: family == .systemSmall ? .photo : .ambient,
                    isAsleep: first.status.isAsleep
                )
            } else {
                WidgetBackdrop()
            }
        }
    }

    private func small(_ row: MacsEntry.Row) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Spacer(minLength: 4)
                actionLink(row, compact: true)
            }
            Spacer(minLength: 8)
            Text(row.mac.name)
                .font(WidgetStyle.display(21)).tracking(WidgetStyle.tracking(for: 21))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            MacStatusLine(status: row.status, showsGlyph: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(MacWidgetAction(status: row.status, id: row.mac.id).url)
    }

    private func medium(_ row: MacsEntry.Row) -> some View {
        let open = MacWidgetAction(status: row.status, id: row.mac.id)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.mac.name)
                    .font(WidgetStyle.display(24)).tracking(WidgetStyle.tracking(for: 24))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !row.status.isLive { MacStatusLine(status: row.status, showsGlyph: false, isStacked: true) }
                if row.status.isLive, let since = row.liveSince { liveLine(row, since: since) }
                MacAgentStat(row: row)
                Spacer(minLength: 0)
                Link(destination: row.status.isLive ? MacsWidgetLink.make("disconnect", nil) : open.url) {
                    if row.status.isLive {
                        WidgetActionLabel(title: String(localized: "Disconnect"), tint: WidgetStyle.danger)
                    } else {
                        WidgetActionLabel(title: open.title, systemImage: open.symbol)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            MacFigure(frame: row.mac.frame, wallpaper: row.wallpaper, width: 150, isAsleep: row.status.isAsleep)
                .frame(maxHeight: .infinity, alignment: .bottomTrailing)
        }
        .widgetURL(open.url)
    }

    /// The path and the running clock in one line, as `LAN · 12:34`.
    private func liveLine(_ row: MacsEntry.Row, since: Date) -> some View {
        Text("\(row.livePath ?? String(localized: "Connected")) · \(Text(since, style: .timer))")
            .font(WidgetStyle.detail.monospacedDigit())
            .foregroundStyle(.white.opacity(0.6))
            .lineLimit(1)
    }

    private func large(_ row: MacsEntry.Row) -> some View {
        let others = entry.rows.dropFirst().prefix(4)
        return VStack(alignment: .leading, spacing: 0) {
            if others.isEmpty {
                Spacer(minLength: 0)
                MacFigure(frame: row.mac.frame, wallpaper: row.wallpaper, width: 250, isAsleep: row.status.isAsleep)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 20)
                hero(row, nameSize: 26)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: 20) {
                    MacFigure(frame: row.mac.frame, wallpaper: row.wallpaper, width: 158, isAsleep: row.status.isAsleep)
                    hero(row, nameSize: 24)
                }
                .frame(height: 158)
                Spacer(minLength: 14)
                Rectangle().fill(WidgetStyle.hairline).frame(height: 0.5)
                Spacer(minLength: 14)
                VStack(spacing: 0) {
                    ForEach(others) { other in
                        MacListRow(row: other)
                        if other.id != others.last?.id { Spacer(minLength: 12) }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The first Mac's name, its status and its action, beside or under its picture.
    private func hero(_ row: MacsEntry.Row, nameSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(row.mac.name)
                .font(WidgetStyle.display(nameSize)).tracking(WidgetStyle.tracking(for: nameSize))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            MacStatusLine(status: row.status, showsGlyph: false)
            Spacer(minLength: 4)
            actionLink(row, compact: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func actionLink(_ row: MacsEntry.Row, compact: Bool) -> some View {
        let action = MacWidgetAction(status: row.status, id: row.mac.id)
        return Link(destination: action.url) {
            WidgetActionLabel(title: compact ? "\(action.title), \(row.mac.name)" : action.title, systemImage: action.symbol, compact: compact)
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 4) {
            MacFigure(wallpaper: nil, width: family == .systemSmall ? 64 : 96)
            Spacer(minLength: 10)
            Text("No Mac yet")
                .font(WidgetStyle.display(19)).tracking(WidgetStyle.tracking(for: 19))
                .foregroundStyle(.white)
            Text("Pair a Mac in Peering and it appears here.")
                .font(WidgetStyle.detail)
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(MacsWidgetLink.connect(nil))
    }
}

/// One more Mac under the first: its picture, name and status, and its action as a round button.
private struct MacListRow: View {
    let row: MacsEntry.Row

    var body: some View {
        HStack(spacing: 12) {
            MacFigure(frame: row.mac.frame, wallpaper: row.wallpaper, width: 56, isAsleep: row.status.isAsleep)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.mac.name)
                    .font(WidgetStyle.rowTitle)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                MacStatusLine(status: row.status)
            }
            Spacer(minLength: 8)
            let action = MacWidgetAction(status: row.status, id: row.mac.id)
            Link(destination: action.url) {
                WidgetActionLabel(title: "\(action.title), \(row.mac.name)", systemImage: action.symbol, compact: true)
            }
        }
    }
}
