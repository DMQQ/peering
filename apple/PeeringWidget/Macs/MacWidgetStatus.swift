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

    /// A small widget names the state in a capsule only when it is news; "last connected" reads from the time under the name.
    var isWorthAChip: Bool {
        switch self {
        case .lastConnected, .neverConnected: false
        case .inUse, .connected, .locked, .offline: true
        }
    }

    /// Drawn grey: the relay says the Mac is not there.
    var isAsleep: Bool {
        if case .offline = self { true } else { false }
    }
}

/// The small glyph before a status: state blue for a live session, the one colour a status gets.
struct MacStatusGlyph: View {
    let status: MacWidgetStatus

    var body: some View {
        switch status {
        case .inUse, .connected:
            WidgetDot(color: WidgetStyle.stateOnDark)
        case .locked:
            Image(systemName: "lock.fill").font(.system(size: 8, weight: .bold))
        case .offline:
            Image(systemName: "moon.fill").font(.system(size: 8, weight: .bold))
        case .lastConnected, .neverConnected:
            WidgetDot(color: .white.opacity(0.45))
        }
    }
}

/// The status in a dark capsule, readable over any wallpaper.
struct MacStatusChip: View {
    let status: MacWidgetStatus

    var body: some View {
        HStack(spacing: 5) {
            MacStatusGlyph(status: status)
            Text(status.label)
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.white.opacity(0.9))
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.black.opacity(0.45), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
    }
}

/// When the status last changed, if it has a time.
struct MacStatusTime: View {
    let status: MacWidgetStatus

    var body: some View {
        if let date = status.date {
            Text(date, format: .relative(presentation: .named))
                .font(WidgetStyle.detail)
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
        }
    }
}

/// "Last connected · 5 minutes ago" in one line, the time dropped when there is none.
struct MacStatusLine: View {
    let status: MacWidgetStatus

    var body: some View {
        HStack(spacing: 5) {
            MacStatusGlyph(status: status)
            Text(status.label)
            if let date = status.date {
                Text(date, format: .relative(presentation: .named))
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
        .font(WidgetStyle.detail)
        .foregroundStyle(.white.opacity(0.6))
        .lineLimit(1)
    }
}
