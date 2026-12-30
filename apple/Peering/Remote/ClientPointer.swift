import PeeringKit
import RemoteCore
import SwiftUI

/// Where the phone draws the Mac's pointer. A class of its own so the session's screen does not read it: that screen was rebuilt on every sample of a 120 Hz drag.
@MainActor @Observable
final class ClientPointerPlace {
    var point = NormalizedPoint(x: 0.5, y: 0.5)
}

/// The only reader of the pointer's place, so a move redraws the pointer and nothing else.
struct ClientPointer: View {
    let place: ClientPointerPlace
    let canvas: CGSize
    let pixelSize: CGSize?
    let zoom: CGFloat
    let pan: CGSize
    let clicks: Int
    let isHolding: Bool

    var body: some View {
        if let point = CanvasGeometry.point(normalized: place.point, bounds: canvas, pixelSize: pixelSize, zoom: zoom, pan: pan) {
            ClickRing(clicks: clicks)
                .position(point)
            glyph
                .position(x: point.x + 16 - 3, y: point.y + 16 - 2.75)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// The arrow, or a blue grabbing hand while something is being dragged. SF Symbols has no closed fist.
    private var glyph: some View {
        Image(systemName: isHolding ? "hand.pinch.fill" : "cursorarrow")
            .font(.system(size: 25, weight: .semibold))
            .foregroundStyle(isHolding ? ColorPalette.accent : .white)
            .shadow(color: .black.opacity(0.9), radius: 0, x: 1.5, y: 1.5)
            // The arrow's tip is drawn about 3 pt in from its top-left corner (measured at this size and weight), so without the offset at the call it pointed below and right of the Mac's pointer.
            .frame(width: 32, height: 32, alignment: .topLeading)
    }
}

/// Watches the Mac's own mouse from a body of its own, for the reason ``ClientPointerPlace`` gives.
struct HostPointerWatch: ViewModifier {
    let model: SessionModel
    let moved: (HostPointer) -> Void

    func body(content: Content) -> some View {
        content.onChange(of: model.hostPointer, initial: true) { _, reported in moved(reported) }
    }
}
