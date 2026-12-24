import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    static let pointerPadHeight: CGFloat = 228

    var pointerPad: some View { pointerPad(height: Self.pointerPadHeight, outlined: true) }

    /// Upright the pad brings its own wheel: the free-standing one is under the panel.
    var trackpadRow: some View {
        HStack(spacing: ChromeMetrics.panelGap) {
            if windowSize.height > windowSize.width {
                ScrollWheelView(
                    onNotch: wheelNotch(_:),
                    label: wheelLabel,
                    height: Self.pointerPadHeight,
                    outlined: true
                )
            }
            pointerPad
        }
    }

    /// `outlined` inside a panel's own glass; free-standing it is a filled card like the rest.
    func pointerPad(height: CGFloat, outlined: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return ZStack {
            if !outlined { Color.white.opacity(0.07) }
            RemoteDockDotField(touches: pointerPadTouches, ripple: pointerPadRipple)
            RemoteDockPad(actions: pointerPadActions)
        }
        .clipShape(shape)
        .frame(height: height)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { pointerPadSize = $0 }
        // Outlined, not glass: it sits inside the panel's own glass, and glass on glass reads as one muddy surface.
        .overlay { if outlined { shape.strokeBorder(.white.opacity(0.14), lineWidth: 1) } }
        .contentShape(shape)
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Trackpad"))
    }

    private var pointerPadActions: RemoteDockPadActions {
        RemoteDockPadActions(
            onMove: movePointer(byPadFraction:),
            onTap: sendJoystickClick,
            onTwoFingerTap: sendJoystickRightClick,
            onScroll: scrollFromPad,
            onPinchMove: { travel in movePicture { $0.pan(by: travel) } },
            onDragBegin: {
                guard !isDragLocked else { return }
                isPointerPadDragging = true
                model.send(.mouseMove(to: remoteCursor))
                model.send(.mouseDown(button: .left))
            },
            onDragEnd: {
                guard isPointerPadDragging, !isDragLocked else { return }
                isPointerPadDragging = false
                model.send(.mouseUp(button: .left))
            },
            onTouch: { pointerPadTouches = $0 },
            onPress: { pointerPadRipple = RemoteDockRipple(point: $0, start: .now) },
            onSwipe: { swipe in
                for command in swipe.commands(spaces: model.catalog?.spaceInfo) { model.send(command) }
            },
            onZoom: { zoomPicture(by: $0, around: pointerZoomAnchor) },
            onZoomEnd: { finishPictureZoom() }
        )
    }

    /// As two fingers on the picture do: they move a zoomed picture, and scroll the Mac when it is fitted.
    private func scrollFromPad(_ travel: CGSize) {
        if effectiveZoom > 1.01 {
            movePicture { $0.pan(by: travel) }
        } else {
            model.send(.scroll(dx: travel.width * ScrollNotch.pixelsPerPoint, dy: travel.height * ScrollNotch.pixelsPerPoint))
        }
    }

    /// One scale for both axes, taken from the pad's width: a pad is wider than it is tall, so scaling each axis by its own length made a point of upward travel worth three of sideways.
    private func movePointer(byPadFraction fraction: CGSize) {
        let points = model.capturePointSize
        guard pointerPadSize.width > 0, points.width > 0 else { return }
        let scale = points.width * TrackpadEngine.defaultSensitivity
        let travel = CGSize(
            width: fraction.width * scale,
            height: fraction.height * pointerPadSize.height / pointerPadSize.width * scale
        )
        if isPointerPadDragging {
            // The host posts a joystick move as a plain mouse move, which would not drag what is held; an absolute position with the button down does.
            let speed = CGFloat(model.pointerSpeed)
            advanceClientCursor(by: CGSize(width: travel.width * speed, height: travel.height * speed))
            model.send(.mouseMove(to: remoteCursor))
        } else {
            sendJoystick(travel)
        }
    }
}
