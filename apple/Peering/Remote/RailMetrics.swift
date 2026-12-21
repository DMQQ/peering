import SwiftUI

/// What a rail's buttons measure, read from the environment so one button type serves a rail on the phone held upright and the roomier one beside a landscape picture.
struct RailMetrics: Equatable {
    var width: CGFloat
    var buttonHeight: CGFloat
    var iconSize: CGFloat
    var captionSize: CGFloat

    static let standard = RailMetrics(width: ChromeMetrics.panelWidth, buttonHeight: ChromeMetrics.buttonHeight, iconSize: 23, captionSize: 10)

    /// Landscape rails sit at the edge under a thumb with room to spare, and the buttons were small for it.
    static let roomy = RailMetrics(width: 64, buttonHeight: 70, iconSize: 26, captionSize: 11)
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
        .overlay(alignment: .top) { overflowChevron("chevron.compact.up", shown: overflow.above) }
        .overlay(alignment: .bottom) { overflowChevron("chevron.compact.down", shown: overflow.below) }
        .animation(Motion.tap, value: overflow)
    }

    private func overflowChevron(_ symbol: String, shown: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(height: 14)
            .padding(.vertical, 3)
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
