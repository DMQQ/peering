import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    /// A finger moving over the picture steers the pointer from where it is, as a trackpad does, rather than putting it down under the fingertip: the fingertip covers the thing being aimed at, and a drag that began as a press made every swipe a selection.
    func moveCursor(by delta: CGSize) {
        let travel = CanvasGeometry.normalizedTravel(of: delta, bounds: canvasSize, pixelSize: model.capturePixelSize, zoom: effectiveZoom)
        guard travel != .zero else { return }
        let speed = model.pointerSpeed
        place(NormalizedPoint(
            x: min(max(remoteCursor.x + Double(travel.width) * speed, 0), 1),
            y: min(max(remoteCursor.y + Double(travel.height) * speed, 0), 1)
        ))
        followPointer()
        // An absolute position, not a joystick delta: the host posts a delta as a plain move, which would not drag what is held.
        model.send(.mouseMove(to: remoteCursor))
    }

    /// Upright, the hold presses under the finger, so text is selected where it is touched. Sideways it presses at the pointer, which the stick steers.
    func beginHoldDrag(at point: CGPoint) {
        withAnimation(Motion.tap) { isHoldDragging = true }
        if !isSideways, let target = normalized(point) { place(target) }
        model.send(.mouseMove(to: remoteCursor))
        model.send(.mouseDown(button: .left))
    }

    func moveHoldDrag(to point: CGPoint, by delta: CGSize) {
        guard !isSideways else { return moveCursor(by: delta) }
        guard let target = normalized(point) else { return }
        place(target)
        model.send(.mouseMove(to: remoteCursor))
    }

    func endHoldDrag() {
        guard isHoldDragging else { return }
        withAnimation(Motion.tap) { isHoldDragging = false }
        model.send(.mouseMove(to: remoteCursor))
        model.send(.mouseUp(button: .left))
    }

    /// Floats under the status bar rather than inside it, so the state is seen with the hand that is holding it.
    var holdDragPill: some View {
        Label(String(localized: "Dragging"), systemImage: "hand.draw.fill")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(ColorPalette.ink)
            .padding(.horizontal, 14)
            .frame(height: 34)
            .glassSurface(in: Capsule(), tint: ColorPalette.accent)
            .padding(.top, ChromeMetrics.edgeInset + 6)
            .frame(maxHeight: .infinity, alignment: .top)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
            .allowsHitTesting(false)
            .accessibilityAddTraits(.updatesFrequently)
    }
}
