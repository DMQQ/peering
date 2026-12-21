import PeeringKit
import SwiftUI

enum ChromeMetrics {
    static let panelWidth: CGFloat = 54
    static let cornerRadius: CGFloat = 20
    /// A capsule's corner is half its height and cut into the controls of a three-row pill, so the pill takes two radii instead.
    static let pillCollapsedRadius: CGFloat = 30
    static let pillExpandedRadius: CGFloat = 26
    static let statusBarMaxWidth: CGFloat = 460
    static let railPadding: CGFloat = 4
    static let railSidePadding: CGFloat = 4
    static let edgeInset: CGFloat = 8
    static let bottomInset: CGFloat = 22
    static let panelGap: CGFloat = 8
    /// The landscape side margin the picture keeps clear of the rails. Applied to the bounds the picture is laid out in, not the video alone, because every window rect is measured against the rectangle the pixels are drawn in.
    static let pictureInset: CGFloat = 0.125
    static let buttonGap: CGFloat = 2
    static let panelPadding: CGFloat = 5
    /// Taller than wide: square left the icon and caption fighting for height.
    static let buttonHeight: CGFloat = 62
    static let wheelHeight: CGFloat = 120
    static let quickKeySize: CGFloat = 60
    /// Where the foldable's reserved right strip has its camera hole and clock, measured on its simulator. A rail in the strip starts below `clearance` and centres on the icons, `centreInset` in from the screen's right edge. The outer display held upright and the unfolded display on its side differ.
    struct ReservedStrip {
        let clearance: CGFloat
        let centreInset: CGFloat
    }

    static let reservedStripUpright = ReservedStrip(clearance: 168, centreInset: 48)
    static let reservedStripSideways = ReservedStrip(clearance: 104, centreInset: 48)

    static let dockColumns = 5
    /// The width a dock button gets on a phone, which is what a wider dock adds one more column per.
    static let dockCellWidth: CGFloat = 60
    static let dockCollapsedHeight = buttonHeight + railPadding * 2

    static let dockDotsGap: CGFloat = 6
    /// How much of the next dock page shows at the edge of a dock that pages sideways.
    static let dockPeek: CGFloat = 26
    /// What the dock keeps clear at each end for a page chevron.
    static let dockChevronRoom: CGFloat = 20
    /// Every vertical line in the dock: between the apps and their buttons, and between groups of controls.
    static let dockDividerHeight: CGFloat = 26

    /// What a panel above must stay clear of: the dock is one row and never grows.
    static let dockStandingHeight = dockCollapsedHeight

    static let dockCollapsedRadius: CGFloat = dockCollapsedHeight / 2

    static let dockWidthFraction: CGFloat = 0.96
    static let panelCornerRadius: CGFloat = 22
}

enum Motion {
    /// The spring behind ``settle`` as numbers: the picture's zoom and pan are a `UIView` layer transform written per frame, so the curve must be evaluated, not handed to SwiftUI.
    static let settleResponse: Double = 0.34
    static let settleDamping: Double = 0.84

    static let pictureResponse: Double = 0.24

    static let settle = Animation.spring(response: settleResponse, dampingFraction: settleDamping)

    /// The spring's own solution, so a movement outside the animation system matches. Damping of 1 or more is treated as 1 (critically damped).
    static func settleProgress(
        at time: Double,
        response: Double = settleResponse,
        damping: Double = settleDamping
    ) -> Double {
        guard time > 0 else { return 0 }
        let omega = 2 * Double.pi / response
        let zeta = min(max(damping, 0), 1)
        guard zeta < 1 else {
            return 1 - exp(-omega * time) * (1 + omega * time)
        }
        let damped = omega * (1 - zeta * zeta).squareRoot()
        return 1 - exp(-zeta * omega * time)
            * (cos(damped * time) + (zeta * omega / damped) * sin(damped * time))
    }

    static let tap = Animation.smooth(duration: 0.18)

    /// Critically damped: give in a dozen staggered pieces would leave the last frames disagreeing about which way is down.
    static let arrive = Animation.spring(response: 0.52, dampingFraction: 1)

    /// Two curves so the mark does not take the diagonal. They must share a duration or the mark lands, moves again and lands.
    static let travel = Animation.timingCurve(0.3, 0.6, 0.32, 1, duration: 0.88)
    static let rise = Animation.timingCurve(0.55, 0.12, 0.32, 1, duration: 0.88)

    /// Less damped than `settle`: the overshoot past the final size is the effect, and the give must scale with the distance travelled.
    static let morph = Animation.spring(response: 0.4, dampingFraction: 0.68)
}

enum ColorPalette {
    static let ink = Color.white
    static let onInk = Color.black
    /// The one colour in the app: marks what is on and nothing else uses it. System blue because it already means selected on the phone.
    static let accent = Color.blue

    static let selectedFill = Color.blue

    /// A fade alone cannot show a press over video: dimming a white glyph reads as switching off.
    static let pressedFill = Color.white.opacity(0.22)

    static let danger = Color(red: 0.98, green: 0.45, blue: 0.40)
    static let caution = Color(red: 0.97, green: 0.75, blue: 0.35)
    /// Added lines in a diff, the one green outside latency. Removed lines reuse ``danger``.
    static let added = Color(red: 0.36, green: 0.82, blue: 0.51)
    static let surface = Color.white.opacity(0.07)
    /// Near-black rather than black: pure #000 next to a video's blacks makes the picture look inset.
    static let backdrop = Color(red: 0.04, green: 0.04, blue: 0.045)
    /// A sheet sits over the screen it was opened from, which is already ``backdrop``: on the same colour its edge and its content vanish into the page. A step lighter, still dark and tinted, keeps it apart without turning it grey.
    static let sheetBackdrop = Color(red: 0.095, green: 0.095, blue: 0.105)

    /// Heavy on purpose: the backdrop is a picture that can be anything, and a thin frost over a blank document lands within points of ``ink``. The one number to turn if the fallback reads wrong.
    static let glassTint = backdrop.opacity(0.70)
    static let glassBlackTint = Color.black.opacity(0.25)
    /// Supporting text on a glass sheet: the system's secondary and tertiary greys sink into the dark glass behind them.
    static let onGlassSecondary = Color.white.opacity(0.78)
    static let onGlassTertiary = Color.white.opacity(0.6)

    static func reading(_ milliseconds: Double) -> Color {
        // Hue rather than brightness, the one break from the palette's rule: three shades of white at arm's length are one shade.
        // Bands live in ``LatencyQuality``, which also drives the pill's word: one set of thresholds.
        switch LatencyQuality.of(milliseconds: milliseconds) {
        case .good: return .green
        case .fair: return .yellow
        case .poor: return .orange
        }
    }
}

struct TopGlow: View {
    var body: some View {
        RadialGradient(
            colors: [.white.opacity(0.07), .clear],
            center: .top,
            startRadius: 0,
            endRadius: 460
        )
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct AppBackdrop: View {
    var body: some View {
        ZStack {
            ColorPalette.backdrop
            TopGlow()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// The one place the display face is named, so a change of face is one edit.
enum DisplayFont {
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .serif)
    }

    static func display(_ style: Font.TextStyle) -> Font {
        .system(style, design: .serif).weight(.bold)
    }

    /// The navigation bar is UIKit's and does not read SwiftUI fonts, so its large and inline titles are given the face here.
    /// Also inside the bar's appearances: a `toolbarBackground` (the SSH shell sets one) builds the bar a fresh appearance, and
    /// the Servers stack's bar kept the system face after a shell had been opened in it.
    @MainActor
    static func applyToNavigationTitles() {
        func face(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            return base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? base
        }
        let large: [NSAttributedString.Key: Any] = [.font: face(34, .bold)]
        let inline: [NSAttributedString.Key: Any] = [.font: face(17, .semibold)]
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = large
        bar.titleTextAttributes = inline
        func appearance(transparent: Bool) -> UINavigationBarAppearance {
            let appearance = UINavigationBarAppearance()
            if transparent { appearance.configureWithTransparentBackground() } else { appearance.configureWithDefaultBackground() }
            appearance.largeTitleTextAttributes = large
            appearance.titleTextAttributes = inline
            return appearance
        }
        bar.standardAppearance = appearance(transparent: false)
        bar.compactAppearance = appearance(transparent: false)
        bar.scrollEdgeAppearance = appearance(transparent: true)
    }
}

/// `.font()` is discrete; `Animatable` re-renders at each frame's size so a resizing label glides with the rest.
struct AnimatableDisplay: ViewModifier, Animatable {
    var size: CGFloat
    var tracking: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(size, tracking) }
        set {
            size = newValue.first
            tracking = newValue.second
        }
    }

    func body(content: Content) -> some View {
        content
            .font(DisplayFont.display(size))
            .tracking(tracking)
    }
}

struct IconTile: View {
    let symbol: String
    var size: CGFloat = 42

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.405, weight: .medium))
            .foregroundStyle(ColorPalette.ink)
            .frame(width: size, height: size)
            .background {
                RoundedRectangle(cornerRadius: size * 0.286, style: .continuous)
                    .fill(ColorPalette.ink.opacity(0.12))
            }
    }
}

struct Wordmark: View {
    let size: CGFloat
    let tracking: CGFloat

    var body: some View {
        Text("Peering")
            .modifier(AnimatableDisplay(size: size, tracking: tracking))
            .sheen()
    }
}

struct TabScreenHeader: View {
    let title: String
    let detail: String?

    init(_ title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // The detail stays in the system face: a sentence set in the display face would read as a second title.
            Text(title)
                .font(DisplayFont.display(34))
                .tracking(-1.2)
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
    }
}

struct SectionLabel: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}
