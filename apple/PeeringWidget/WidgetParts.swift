import SwiftUI
import WidgetKit

/// The line a Home Screen widget starts with: its symbol in blue, its name, and at most one short fact on the right.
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
                .foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing)
                    .foregroundStyle(trailingIsUrgent ? WidgetStyle.state : .white.opacity(0.55))
            }
        }
        .font(WidgetStyle.heading)
        .tracking(0.2)
        .lineLimit(1)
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

/// How far through its plan a chat is, as a blue arc on a faint track.
struct ProgressRing: View {
    let done: Int
    let total: Int
    var size: CGFloat = 40
    var lineWidth: CGFloat = 4

    var body: some View {
        let fraction = total > 0 ? min(1, Double(done) / Double(total)) : 0
        ZStack {
            Circle().stroke(.white.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(WidgetStyle.state, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
        }
        .frame(width: size, height: size)
    }
}

/// A widget's primary action, blue as the app's primary buttons are. Round with only its symbol where words do not fit.
struct WidgetActionLabel: View {
    let title: String
    let systemImage: String
    var compact = false

    var body: some View {
        Group {
            if compact {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 30, height: 30)
                    .background(WidgetStyle.state, in: Circle())
                    .accessibilityLabel(Text(verbatim: title))
            } else {
                HStack(spacing: 5) {
                    Text(title)
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .bold))
                }
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 32)
                .background(WidgetStyle.state, in: Capsule())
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
                .lineLimit(1)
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

/// Every medium widget: the heading across the top, the hero on the left, a hairline, then up to two rows, which is all the height allows.
struct WidgetSplit<Hero: View, Rows: View>: View {
    let heading: WidgetHeading
    @ViewBuilder let hero: Hero
    @ViewBuilder let rows: Rows

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            heading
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

/// Every small widget: the heading, then the hero at the bottom.
struct WidgetSmall<Hero: View>: View {
    let heading: WidgetHeading
    @ViewBuilder let hero: Hero

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            Spacer(minLength: 6)
            hero
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
