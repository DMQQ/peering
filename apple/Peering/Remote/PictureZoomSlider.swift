import PeeringKit
import SwiftUI

/// The picture's zoom on a slider, on the same log scale as the zoom wheel, so the whole range is one drag where a pinch needs several.
struct PictureZoomSlider: View {
    let zoom: CGFloat
    var onEditingChanged: (Bool) -> Void = { _ in }
    let setZoom: (CGFloat) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "minus.magnifyingglass")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Slider(
                value: Binding(
                    get: { Double(CanvasViewport.wheelPosition(zoom: zoom)) },
                    set: { setZoom(CanvasViewport.zoom(atWheelPosition: CGFloat($0))) }
                ),
                in: 0...1,
                onEditingChanged: onEditingChanged
            )
            .tint(ColorPalette.accent)
            Image(systemName: "plus.magnifyingglass")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Zoom the picture")
    }
}
