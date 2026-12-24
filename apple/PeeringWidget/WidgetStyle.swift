import SwiftUI
import WidgetKit

/// One look for every Home Screen widget, copied from the app's palette in `Peering/Design/Theme.swift`, which this
/// target cannot link: the near-black backdrop, white at opacities, state blue as the only hue, red kept for a failure,
/// and the app's serif display face for whatever a widget leads with.
enum WidgetStyle {
    static let state = Color(red: 10 / 255, green: 132 / 255, blue: 1)
    /// State blue for a glyph, text, dot or arc on the near-black backdrop, where the app's own blue is too dark to read at widget sizes. Fills keep ``state`` so white text on them stays legible.
    static let stateOnDark = Color(red: 0.40, green: 0.65, blue: 1.0)
    static let danger = Color(red: 0.98, green: 0.45, blue: 0.40)
    static let backdrop = Color(red: 0.04, green: 0.04, blue: 0.045)
    /// A dot or glyph for something at rest.
    static let quiet = Color.white.opacity(0.3)
    static let hairline = Color.white.opacity(0.1)

    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .bold) }
    /// Set a little tight, so a name reads as a title and not as body text.
    static func tracking(for size: CGFloat) -> CGFloat { -size * 0.025 }
    static let rowTitle: Font = .system(size: 14, weight: .semibold)
    static let detail: Font = .system(size: 12, weight: .medium)
    static let heading: Font = .system(size: 12, weight: .semibold)
}

extension View {
    /// A button or chip as glass where the system has it, and as a flat fill before that.
    @ViewBuilder
    func widgetGlass<S: Shape>(_ fill: Color, in shape: S) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.tint(fill), in: shape)
        } else {
            background(fill, in: shape)
        }
    }
}

/// Reads the family once, so a layout takes it as a value and draws the same outside a widget (`Tools/WidgetRender`).
struct FamilyReader<Content: View>: View {
    @Environment(\.widgetFamily) private var family
    @ViewBuilder let content: (WidgetFamily) -> Content

    var body: some View { content(family) }
}

extension View {
    /// Dark whatever the system appearance: the content is white at opacities, which a light container would swallow.
    func peeringWidgetContainer<Background: View>(@ViewBuilder _ background: () -> Background) -> some View {
        environment(\.colorScheme, .dark)
            .containerBackground(for: .widget) { background() }
    }
}

/// The app's near-black, flat: no wash of light and no lit rim, so the widget is a quiet surface and the content leads.
struct WidgetBackdrop: View {
    var body: some View { WidgetStyle.backdrop }
}

/// A Mac's own wallpaper behind its widget: as a photo darkened toward the text, or blurred into light behind a drawn Mac.
struct WallpaperBackdrop: View {
    enum Style { case photo, ambient }

    let wallpaper: CGImage?
    var style: Style = .photo
    var isAsleep = false

    var body: some View {
        if let wallpaper {
            ZStack {
                WidgetStyle.backdrop
                // In an overlay, so the filled picture takes the widget's size rather than lending the widget its own.
                Color.clear.overlay {
                    Image(decorative: wallpaper, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: style == .ambient ? 14 : 0)
                        .scaleEffect(style == .ambient ? 1.2 : 1)
                        .saturation(isAsleep ? 0.15 : 1)
                        .opacity(isAsleep ? 0.6 : 1)
                }
                .clipped()
                switch style {
                case .photo:
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.1), location: 0),
                            .init(color: .black.opacity(0.3), location: 0.4),
                            .init(color: .black.opacity(0.82), location: 1),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                case .ambient:
                    Color.black.opacity(0.55)
                }
            }
        } else {
            WidgetBackdrop()
        }
    }
}
