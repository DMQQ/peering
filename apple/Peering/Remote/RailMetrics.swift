import SwiftUI

/// What a rail's buttons measure, read from the environment so one button type serves a rail on the phone held upright and the roomier one beside a landscape picture.
struct RailMetrics: Equatable {
    var width: CGFloat
    var buttonHeight: CGFloat
    var iconSize: CGFloat
    var captionSize: CGFloat
    /// A light edge that fades down the capsule: on the black bars beside the picture the dark glass had no edge to read.
    var hasRim: Bool

    static let standard = RailMetrics(width: ChromeMetrics.panelWidth, buttonHeight: ChromeMetrics.buttonHeight, iconSize: 23, captionSize: 10, hasRim: false)

    /// Landscape rails sit at the edge under a thumb with room to spare, and the buttons were small for it.
    static let roomy = RailMetrics(width: 64, buttonHeight: 70, iconSize: 26, captionSize: 11, hasRim: true)
}

private struct RailMetricsKey: EnvironmentKey {
    static let defaultValue = RailMetrics.standard
}

extension EnvironmentValues {
    var railMetrics: RailMetrics {
        get { self[RailMetricsKey.self] }
        set { self[RailMetricsKey.self] = newValue }
    }
}

/// Which way a rail still has buttons out of sight, so it can say so.
struct RailOverflow: Equatable {
    var above = false
    var below = false
}

extension View {
    /// Fades the rail's ends that have more beyond them and draws a chevron there: a rail that simply stops mid-button looks cut off, not scrollable.
    func railScrollHints(_ overflow: RailOverflow) -> some View {
        mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(overflow.above ? 0.05 : 1), .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: 30)
                Rectangle()
                LinearGradient(colors: [.black, .black.opacity(overflow.below ? 0.05 : 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 30)
            }
        }
        .overlay(alignment: .top) { ScrollChevron(symbol: "chevron.compact.up", isShown: overflow.above) }
        .overlay(alignment: .bottom) { ScrollChevron(symbol: "chevron.compact.down", isShown: overflow.below) }
        .animation(Motion.tap, value: overflow)
    }
}

/// The arrow that says a strip goes on past its edge: near white and heavy, because the secondary grey vanished against the glass.
struct ScrollChevron: View {
    let symbol: String
    let isShown: Bool

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(.white.opacity(0.92))
            .frame(minWidth: 14, minHeight: 14)
            .padding(3)
            .opacity(isShown ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// An icon for a round control, or with a caption under it where the control sits in the landscape capsule, whose rail neighbours all carry one.
struct CapsuleControlLabel: View {
    let symbol: String
    var caption: String?
    var tint: Color = ColorPalette.ink

    @Environment(\.railMetrics) private var metrics

    var body: some View {
        if let caption {
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .font(.system(size: metrics.iconSize, weight: .medium))
                Text(caption)
                    .font(.system(size: metrics.captionSize))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(tint)
            .frame(minWidth: metrics.width - 8, maxWidth: .infinity)
            // Shorter than a rail button: the apps tray below shares this column and needs the height.
            .frame(height: metrics.buttonHeight - 12)
        } else {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
        }
    }
}

extension View {
    /// The edge of a capsule as a gradient, bright where the light falls on its top and gone by the bottom, so the glass is bounded without a flat outline or a grey fill.
    func capsuleRim<S: InsettableShape>(in shape: S, isShown: Bool = true) -> some View {
        overlay {
            if isShown {
                shape
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.55), .white.opacity(0.18), .white.opacity(0.04)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.5
                    )
                    .allowsHitTesting(false)
            }
        }
    }
}
