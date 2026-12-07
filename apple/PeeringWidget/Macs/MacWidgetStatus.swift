import SwiftUI
import WidgetKit

/// What the widget can truthfully say about a Mac: only what the app wrote to the shared store.
/// Asleep and locked are not here because the phone learns them only inside a live session.
enum MacWidgetStatus: Equatable {
    case inUse
    case connected
    case lastConnected(Date)
    case neverConnected

    init(mac: SharedStore.KnownMac, connectedIDs: Set<String>, activeID: String?) {
        if mac.id == activeID {
            self = .inUse
        } else if connectedIDs.contains(mac.id) {
            self = .connected
        } else if let date = mac.lastConnected {
            self = .lastConnected(date)
        } else {
            self = .neverConnected
        }
    }

    var label: String {
        switch self {
        case .inUse: String(localized: "In use")
        case .connected: String(localized: "Connected")
        case .lastConnected: String(localized: "Last connected")
        case .neverConnected: String(localized: "Not connected yet")
        }
    }

    var isLive: Bool { self == .inUse || self == .connected }

    var date: Date? {
        if case .lastConnected(let date) = self { date } else { nil }
    }
}

/// The small glyph before a status line; the only colour on the widget.
struct MacStatusGlyph: View {
    let status: MacWidgetStatus

    var body: some View {
        if status.isLive {
            Circle()
                .fill(.green)
                .frame(width: 7, height: 7)
                .widgetAccentable()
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
