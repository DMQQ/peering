import SwiftUI

/// The host's palette, in the same world as the client's.
enum HostPalette {
    // MARK: Stage

    static let backdrop = Color(red: 0.04, green: 0.04, blue: 0.045)

    /// A panel resting on the stage.
    static let surface = Color.white.opacity(0.07)
    /// A row, tile or hover inside a panel. Twice the panel's own lift, so the two never read
    /// as the same surface at two sizes.
    static let raised = Color.white.opacity(0.13)

    static let stageLight = LinearGradient(
        colors: [Color.white.opacity(0.035), .clear],
        startPoint: .top,
        endPoint: .center
    )

    // MARK: Ink

    static let ink = Color.white
    static let muted = Color.white.opacity(0.62)
    /// The quietest tone that still reads: idle, absent, switched off.
    static let faint = Color.white.opacity(0.46)

    // MARK: Edges

    static let hairline = Color.white.opacity(0.08)
    /// What the system-drawn controls are tinted with, and a trap worth writing down.
    static let controlTint = Color.primary

    // MARK: State

    /// The one colour in the app.
    static let accent = Color.blue

    /// State colours are reserved for operational feedback, never decoration.
    static let success = Color(red: 0.36, green: 0.85, blue: 0.55)
    static let caution = Color(red: 0.97, green: 0.71, blue: 0.30)
    static let danger = Color(red: 0.98, green: 0.45, blue: 0.40)

    // MARK: Measure

    static let panelRadius: CGFloat = 14
    static let controlRadius: CGFloat = 10
}

enum HostDisplayFont {
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .serif)
    }
}

enum HostMotion {
    static let hover = Animation.spring(response: 0.24, dampingFraction: 0.86)
    static let press = Animation.spring(response: 0.18, dampingFraction: 0.78)
    static let state = Animation.spring(response: 0.36, dampingFraction: 0.88)
}

extension View {
    func hostCaption(_ color: Color = HostPalette.muted) -> some View {
        font(.caption)
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }

    func hostBody(_ color: Color = HostPalette.muted) -> some View {
        font(.system(size: 13))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }

    func hostSwitch() -> some View {
        labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(HostPalette.accent)
    }

    /// A card is a lighter tone of the page behind it: no border, no shadow.
    func hostPanel(cornerRadius: CGFloat = HostPalette.panelRadius) -> some View {
        background(HostPalette.surface, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Every button in the window: filled, so it reads as one; blue for the thing to do next.
struct HostButtonStyle: ButtonStyle {
    var isPrimary = false
    /// For the one switch a screen is about.
    var isLarge = false
    /// Says something is on, where the button leads to its setting.
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        HostButtonBody(isPrimary: isPrimary, isLarge: isLarge, isOn: isOn, configuration: configuration)
    }

    /// A view, because hover needs somewhere to live and a `ButtonStyle` has nowhere.
    private struct HostButtonBody: View {
        let isPrimary: Bool
        let isLarge: Bool
        let isOn: Bool
        let configuration: Configuration

        @State private var isHovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: isLarge ? 15 : 13, weight: .semibold))
                .foregroundStyle(configuration.role == .destructive ? HostPalette.danger : isOn ? HostPalette.accent : .white)
                .padding(.horizontal, isLarge ? 26 : 14)
                .frame(minHeight: isLarge ? 40 : 30)
                .background(isPrimary ? HostPalette.accent : HostPalette.raised, in: Capsule())
                .brightness(isHovering && isEnabled ? 0.08 : 0)
                .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
                .contentShape(Capsule())
                .animation(HostMotion.press, value: configuration.isPressed)
                .animation(HostMotion.hover, value: isHovering)
                .onHover { isHovering = $0 }
        }
    }
}

extension ButtonStyle where Self == HostButtonStyle {
    static var hostPrimary: HostButtonStyle { HostButtonStyle(isPrimary: true) }
    static var hostSecondary: HostButtonStyle { HostButtonStyle() }
}
