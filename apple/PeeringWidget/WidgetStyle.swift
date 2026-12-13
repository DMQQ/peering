import SwiftUI
import WidgetKit

/// One look for every Home Screen widget, copied from the app's palette in `Peering/Design/Theme.swift`, which this target cannot link: the app's near-black backdrop, white at opacities, state blue as the only hue, and red kept for a failure.
enum WidgetStyle {
    static let state = Color(red: 10 / 255, green: 132 / 255, blue: 1)
    static let danger = Color(red: 0.98, green: 0.45, blue: 0.40)
    static let backdrop = Color(red: 0.04, green: 0.04, blue: 0.045)
    /// A dot or glyph for something at rest.
    static let quiet = Color.white.opacity(0.3)

    /// The one line a small widget leads with.
    static let lead: Font = .headline
    static let rowTitle: Font = .subheadline.weight(.semibold)
    static let detail: Font = .caption
    static let heading: Font = .caption.weight(.semibold)
    static let count: Font = .system(size: 34, weight: .semibold, design: .rounded)
}

extension View {
    /// Dark whatever the system appearance: the content is white at opacities, which a light container would swallow.
    func peeringWidgetContainer() -> some View {
        environment(\.colorScheme, .dark)
            .containerBackground(WidgetStyle.backdrop, for: .widget)
    }
}

/// The line every Home Screen widget starts with: its symbol in blue, its name, and at most one short fact on the right.
struct WidgetHeading: View {
    let title: String
    let systemImage: String
    var trailing: String?
    var trailingIsUrgent = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .foregroundStyle(WidgetStyle.state)
                .widgetAccentable()
            Text(title)
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing)
                    .foregroundStyle(trailingIsUrgent ? WidgetStyle.state : .secondary)
            }
        }
        .font(WidgetStyle.heading)
        .lineLimit(1)
    }
}

/// A row's symbol, drawn as the app draws its icon tiles.
struct WidgetIconTile: View {
    let systemImage: String
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.45, weight: .medium))
            .foregroundStyle(WidgetStyle.state)
            .frame(width: size, height: size)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.286, style: .continuous))
            .widgetAccentable()
    }
}

struct WidgetDot: View {
    let color: Color

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .widgetAccentable()
    }
}

/// The widget's primary action, blue as the app's primary buttons are. With a symbol and no room for words it is a round button.
struct WidgetActionLabel: View {
    let title: String
    let systemImage: String
    var compact = false
    var fullWidth = false

    var body: some View {
        Group {
            if compact {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .background(WidgetStyle.state, in: Circle())
                    .accessibilityLabel(Text(verbatim: title))
            } else {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 34)
                    .background(WidgetStyle.state, in: Capsule())
            }
        }
        .foregroundStyle(.white)
        .widgetAccentable()
    }
}
