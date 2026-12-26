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

/// "Last connected · 5 minutes ago" in one line, the time dropped when there is none.
struct MacStatusLine: View {
    let status: MacWidgetStatus
    var showsGlyph = true
    /// The time under the label, for a column too narrow for both.
    var isStacked = false

    var body: some View {
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 5))
        layout {
            if showsGlyph { MacStatusGlyph(status: status) }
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
