import SwiftUI

extension View {
    /// The tint arrives by inheritance from ``HostPickerView``'s tab view and cannot be exempted from above, so the menu sets its own ink.
    func menuInk() -> some View {
        tint(ColorPalette.ink)
    }

    /// `role: .destructive` colours the label but leaves the symbol to the tint, so a menu with ``menuInk()`` would show a red Delete with a white bin.
    func menuDanger() -> some View {
        tint(ColorPalette.danger)
    }

    /// Every form sheet carries this on its content: dark frosted glass, the page behind showing through softly, so a sheet reads as a layer and not as a grey slab. Inside it ``pageBackdrop()`` and ``pageToolbarBackground()`` paint nothing, or the sheet's own page colour would sit on top of the glass.
    func formSheetBackground() -> some View {
        environment(\.insideFormSheet, true)
            .presentationBackground {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                    ColorPalette.sheetBackdrop.opacity(0.74)
                }
            }
    }

    /// The page colour of a screen, which a screen shown in a form sheet leaves to the sheet's glass.
    /// A page pushed on a sheet's stack passes `isPushed`: left clear, the page it slides over showed through it for the length of the push, as grey ghosts of the old rows.
    func pageBackdrop(isPushed: Bool = false) -> some View {
        modifier(PageBackdrop(isPushed: isPushed))
    }

    func pageToolbarBackground(for bar: ToolbarPlacement = .navigationBar) -> some View {
        modifier(PageToolbarBackground(bar: bar))
    }

    func cardSurface() -> some View {
        self
            .padding(16)
            .cardBackground()
    }

    func cardBackground() -> some View {
        self
            .background {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.clear)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.20), .white.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            }
    }

    func rowSurface() -> some View {
        self
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.09), .white.opacity(0.045)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.white.opacity(0.07))
            }
    }

    /// Glass is the app's only iOS 26 API, called from this file alone so moving the floor is one edit. Glass samples what is behind it and Material does not, so the fallback adds ``ColorPalette/glassTint``. `interactive` is not reproducible below 26.
    @ViewBuilder
    /// `tint` colours the glass itself, so the surface still refracts what is behind it: a white tint is the primary action.
    func glassSurface<S: InsettableShape>(in shape: S, interactive: Bool = false, tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            let glass = Glass.regular.tint(tint ?? ColorPalette.glassBlackTint)
            glassEffect(interactive ? glass.interactive() : glass, in: shape)
        } else {
            background {
                shape
                    .fill(.ultraThinMaterial)
                    .overlay(shape.fill(ColorPalette.glassTint))
                    .overlay(shape.fill(tint?.opacity(0.55) ?? .clear))
                    .overlay {
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.20), .white.opacity(0.05)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                    }
                    // Pinned inside the background: on the view it would flip the content's colours as well.
                    .environment(\.colorScheme, .dark)
            }
        }
    }

    /// The filled blue capsule of a screen's one main action.
    func primaryCapsule(isEnabled: Bool = true) -> some View {
        font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(ColorPalette.accent.opacity(isEnabled ? 1 : 0.35), in: Capsule())
    }

    /// A small light of tinted glass. Below iOS 26 a plain fill: a material this small reads as mud.
    @ViewBuilder
    func glassLight(tint: Color) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.tint(tint), in: Circle())
        } else {
            background(tint, in: Circle())
        }
    }

    /// Glass shapes inside share one sampling of what is behind them. Without it each key of a grid samples the live picture on its own, sixty times over for the combo keys. Spacing 0 keeps neighbouring keys from melting together.
    @ViewBuilder
    func glassGroup() -> some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 0) { self }
        } else {
            self
        }
    }
}

private struct InsideFormSheetKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var insideFormSheet: Bool {
        get { self[InsideFormSheetKey.self] }
        set { self[InsideFormSheetKey.self] = newValue }
    }
}

private struct PageBackdrop: ViewModifier {
    let isPushed: Bool
    @Environment(\.insideFormSheet) private var insideFormSheet

    func body(content: Content) -> some View {
        content.background(insideFormSheet ? (isPushed ? ColorPalette.sheetBackdrop : Color.clear) : ColorPalette.backdrop)
    }
}

private struct PageToolbarBackground: ViewModifier {
    let bar: ToolbarPlacement
    @Environment(\.insideFormSheet) private var insideFormSheet

    func body(content: Content) -> some View {
        if insideFormSheet {
            content.toolbarBackground(.hidden, for: bar)
        } else {
            content
                .toolbarBackground(ColorPalette.backdrop, for: bar)
                .toolbarBackground(.visible, for: bar)
        }
    }
}
