import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    private static let stickDiameter: CGFloat = 104
    private static let knobDiameter: CGFloat = 44
    private static let stickLinger: Duration = .seconds(3)

    /// Upright with the trackpad open there is a pointer control on screen already.
    var showsStick: Bool { !model.isShowingMosaic && (isSideways || openPanel != .trackpad) }

    /// Between the landscape rails, where the stick has the room, the rails step aside for it and the mouse joins it.
    var isSideways: Bool { pictureSideInsets != nil }

    /// A tap goes where it lands, except on the stick left on screen, which clicks at the pointer it just moved.
    func clickTarget(_ point: CGPoint) -> NormalizedPoint? {
        if showsStick, let dragStick, StickZone.hits(point, stickAt: dragStick.origin, diameter: Self.stickDiameter) {
            return remoteCursor
        }
        return normalized(point)
    }

    func moveDragStick(origin: CGPoint, finger: CGPoint?) {
        // Sideways the stick keeps to the lower corners; upright the screen is too narrow to have corners to spare.
        let inWindow = CGPoint(x: origin.x + (pictureSideInsets?.leading ?? 0), y: origin.y)
        // Not under a finger that is selecting: the stick would cover the text.
        guard showsStick, isSideways || !isHoldDragging, !isSideways || StickZone.allows(inWindow, canvas: windowSize) else { return }
        let stick = DragStick(origin: origin, finger: finger, travel: (Self.stickDiameter - Self.knobDiameter) / 2)
        withAnimation(Motion.settle) { dragStick = stick }
    }

    /// Across the screen from the stick, so the other thumb clicks what this one is pointing at.
    var stickMouseLayer: some View {
        ZStack {
            if let dragStick, showsStick, isSideways {
                StickMouse(press: pressStickButton, scroll: { wheelNotch($0); stickClicks += 1 })
                    .position(stickMousePosition(beside: dragStick.origin))
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
    }

    /// Placed against the whole window, the rails being away, then put back into the picture area's coordinates.
    private func stickMousePosition(beside origin: CGPoint) -> CGPoint {
        let leading = pictureSideInsets?.leading ?? 0
        let spot = StickZone.clickButtons(for: CGPoint(x: origin.x + leading, y: origin.y), canvas: windowSize, size: StickMouse.size)
        return CGPoint(x: spot.x - leading, y: spot.y)
    }

    private func pressStickButton(_ button: MouseButton, down: Bool) {
        if down { stickButtonsHeld.insert(button) } else if stickButtonsHeld.remove(button) == nil { return }
        stickClicks += 1
        if down { pointerClicks += 1 }
        // A locked drag already holds the left button: pressing it lets go.
        if button == .left, down, isDragLocked {
            stickButtonsHeld.remove(.left)
            return toggleDragLock()
        }
        place(remoteCursor)
        model.send(.mouseMove(to: remoteCursor))
        model.send(down ? .mouseDown(button: button) : .mouseUp(button: button))
    }

    private func stickFace(knob: CGSize) -> some View {
        Circle()
            .fill(.white.opacity(0.10))
            .overlay(Circle().strokeBorder(.white.opacity(0.30), lineWidth: 1.5))
            .frame(width: Self.stickDiameter, height: Self.stickDiameter)
            .overlay {
                Circle()
                    .fill(.white.opacity(0.45))
                    .frame(width: Self.knobDiameter, height: Self.knobDiameter)
                    .offset(knob)
            }
    }

    /// The joystick, and sideways its mouse, drawn for the walkthrough's tip about them. Sized by layout alone, like the picture's spot.
    var tourStickSpot: some View {
        HStack(spacing: 0) {
            stickFace(knob: .zero)
            if isSideways {
                Spacer(minLength: 0)
                StickMouse(press: { _, _ in }, scroll: { _ in })
            }
        }
        .opacity(tourSpot == .screenStick ? 1 : 0)
        .padding(8)
        .tourAnchor(.screenStick)
        .padding(.horizontal, 24)
        .padding(.bottom, isSideways ? 24 : 240)
        .frame(maxHeight: .infinity, alignment: isSideways ? .bottom : .center)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    var dragStickLayer: some View {
        ZStack {
            if let dragStick, showsStick {
                stickFace(knob: dragStick.knob)
                    .position(dragStick.origin)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: StickLinger(stick: dragStick, clicks: stickClicks, isPressed: !stickButtonsHeld.isEmpty)) {
            guard dragStick?.isHeld == false, stickButtonsHeld.isEmpty else { return }
            try? await Task.sleep(for: Self.stickLinger)
            guard !Task.isCancelled else { return }
            withAnimation(Motion.settle) { dragStick = nil }
        }
    }
}

/// What restarts the stick's wait before it leaves: moving it, or clicking beside it.
private struct StickLinger: Equatable {
    let stick: DragStick?
    let clicks: Int
    let isPressed: Bool
}
