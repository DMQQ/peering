import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

/// No selected state: the accent means "this one is on" elsewhere, and a blue chip read as another kind of control.
extension View {
    /// The expanded pill's control: a 56 pt tile, past the 44 pt touch minimum, with the whole tile taking the tap.
    @ViewBuilder
    func panelTile(destructive: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let tile = self
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(shape)
        if destructive {
            tile.foregroundStyle(ColorPalette.onInk).background(ColorPalette.danger, in: shape)
        } else {
            tile.glassSurface(in: shape, interactive: true)
        }
    }

    /// A flat fill rather than a material: the chips sit inside the pill's own glass.
    @ViewBuilder
    func pillChip(
        filling: Bool = false,
        destructive: Bool = false
    ) -> some View {
        let chip = self
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 7)
            .frame(height: 28)
            .frame(maxWidth: filling ? .infinity : nil)

        // The plain chip's colour is the caller's: the secondary grey made a row of controls read as switched off.
        if destructive {
            chip
                // A filled chip carries the palette's `onInk`: white on the red is unreadable.
                .foregroundStyle(ColorPalette.onInk)
                .background(ColorPalette.danger, in: Capsule())
        } else {
            chip.background(.primary.opacity(0.08), in: Capsule())
        }
    }
}

/// Glyph over word, so a tile's width is not spent on a side-by-side label.
struct PanelTileLabel: View {
    let title: String
    let systemImage: String
    /// For a value such as "150%": read as a localized key its lone `%` is a format directive, and resolving it crashed the app (SIGSEGV in `CFStringCreateWithFormat`).
    var isVerbatim = false

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .medium))
                .frame(height: 22)
            (isVerbatim ? Text(verbatim: title) : Text(LocalizedStringKey(title)))
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 4)
    }
}
