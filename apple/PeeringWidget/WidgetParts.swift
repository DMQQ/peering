import SwiftUI
import WidgetKit

/// The one short fact a medium widget may carry top right. The widget's name is not repeated: the system and the hero already say it.
struct WidgetNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(WidgetStyle.heading)
            .tracking(0.2)
            .foregroundStyle(.white.opacity(0.55))
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// A row's symbol, drawn as the app draws its icon tiles.
struct WidgetIconTile: View {
    let systemImage: String
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: size * 0.286, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.286, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
    }
}

struct WidgetDot: View {
    let color: Color
    var size: CGFloat = 7

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .widgetAccentable()
    }
}

/// A widget's primary action, blue as the app's primary buttons are unless it ends something. Round with only its symbol where words do not fit.
struct WidgetActionLabel: View {
    let title: String
    /// Nil for words alone; the round button is nothing but its symbol, so it always has one.
    var systemImage: String?
    var compact = false
    var tint = WidgetStyle.state
    var fillsWidth = false

    var body: some View {
        Group {
            if compact {
                Image(systemName: systemImage ?? "arrow.right")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 30, height: 30)
                    .background(tint, in: Circle())
                    .accessibilityLabel(Text(verbatim: title))
            } else {
                HStack(spacing: 5) {
                    Text(title)
                    if let systemImage {
                        Image(systemName: systemImage)
                            .font(.system(size: 11, weight: .bold))
                    }
                }
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 32)
                .background(tint, in: Capsule())
            }
        }
        .foregroundStyle(.white)
        .widgetAccentable()
    }
}

/// The one thing a widget leads with: a figure or a name, and a single line under it.
struct WidgetHero: View {
    let figure: String
    var figureSize: CGFloat = 20
    let detail: String
    var detailColor: Color = .white.opacity(0.6)

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(figure)
                .font(WidgetStyle.display(figureSize)).tracking(WidgetStyle.tracking(for: figureSize))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(detail)
                .font(WidgetStyle.detail)
                .foregroundStyle(detailColor)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One item of a medium widget's list: a dot or ring, a title and one line under it.
struct WidgetRow: View {
    let title: String
    let subtitle: String
    var subtitleColor: Color = .white.opacity(0.5)
    let dot: Color
    var isPrivate = false

    var body: some View {
        HStack(spacing: 10) {
            WidgetDot(color: dot)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(WidgetStyle.rowTitle)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .privacySensitive(isPrivate)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(subtitleColor)
                    .lineLimit(1)
            }
        }
    }
}

/// Every medium widget: an optional note across the top, the hero on the left, a hairline, then up to two rows, which is all the height allows.
struct WidgetSplit<Hero: View, Rows: View>: View {
    var note: String?
    @ViewBuilder let hero: Hero
    @ViewBuilder let rows: Rows

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let note { WidgetNote(text: note) }
            HStack(alignment: .top, spacing: 16) {
                hero
                    .frame(width: 118, alignment: .leading)
                    .frame(maxHeight: .infinity, alignment: .bottomLeading)
                Rectangle().fill(WidgetStyle.hairline).frame(width: 1)
                VStack(alignment: .leading, spacing: 10) {
                    rows
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// Every small widget: the hero at the bottom.
struct WidgetSmall<Hero: View>: View {
    @ViewBuilder let hero: Hero

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 6)
            hero
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
