import SwiftUI
import WidgetKit

extension MacWidgetStatus {
    var label: String {
        switch self {
        case .inUse: String(localized: "In use")
        case .connected: String(localized: "Connected")
        case .locked: String(localized: "Locked")
        case .offline: String(localized: "Offline")
        case .lastConnected: String(localized: "Last connected")
        case .neverConnected: String(localized: "Not connected yet")
        }
    }
}

/// The small glyph before a status line; the only colours on the widget.
struct MacStatusGlyph: View {
    let status: MacWidgetStatus

    var body: some View {
        if status.isLive {
            Circle()
                .fill(.green)
                .frame(width: 7, height: 7)
                .widgetAccentable()
        } else if case .locked = status {
            Image(systemName: "lock.fill")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.orange)
                .widgetAccentable()
        } else if case .offline = status {
            Image(systemName: "moon.fill")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.secondary)
        } else {
            Image(systemName: "circle")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.secondary)
        }
    }
}

/// "Last connected · 5 minutes ago" in one line, the time dropped when there is none.
struct MacStatusLine: View {
    let status: MacWidgetStatus
    var font: Font = .caption

    var body: some View {
        HStack(spacing: 5) {
            MacStatusGlyph(status: status)
            Text(status.label)
            if let date = status.date {
                Text(date, format: .relative(presentation: .named))
                    .foregroundStyle(.tertiary)
            }
        }
        .font(font)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}
