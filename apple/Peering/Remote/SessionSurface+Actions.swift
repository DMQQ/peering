import PeeringKit
import RemoteCore
import SwiftUI
import UIKit
import os

extension SessionSurface {
    func sendScroll(dy: Double) {
        model.send(.scroll(dx: 0, dy: dy))
    }

    func wheelNotch(_ notches: Int) {
        sendScroll(dy: Double(notches) * ScrollNotch.pixels)
    }

    var wheelLabel: String {
        String(localized: "Scroll the Mac")
    }

    func sendJoystick(_ travel: CGSize) {
        // The speed multiplies the travel here rather than at the joystick, so every control advances the pointer by it once.
        let speed = CGFloat(model.pointerSpeed)
        let scaled = CGSize(width: travel.width * speed, height: travel.height * speed)
        // A position, not a delta: a delta leaves the Mac to decide where the pointer ends up, and its answer arrives late after a network stall.
        guard model.capturePointSize.width > 0, model.capturePointSize.height > 0 else {
            model.send(.joystickMove(dx: Double(scaled.width), dy: Double(scaled.height)))
            return
        }
        advanceClientCursor(by: scaled)
        model.send(.mouseMove(to: remoteCursor))
    }

    func adoptHostPointer() {
        guard HostPointerAdoption.adopts(
            isTouched: isHoldDragging || !pointerPadTouches.isEmpty,
            hasPlacedPointer: hasPlacedPointer
        ) else { return }
        remoteCursor = model.hostPointer.point
    }

    /// The pointer put somewhere by this phone, which from then on outranks the Mac's reports.
    func place(_ point: NormalizedPoint) {
        remoteCursor = point
        hasPlacedPointer = true
    }

    func advanceClientCursor(by travel: CGSize) {
        let points = model.capturePointSize
        guard points.width > 0, points.height > 0 else { return }
        let nx = min(max(Double(CGFloat(remoteCursor.x) + travel.width / points.width), 0), 1)
        let ny = min(max(Double(CGFloat(remoteCursor.y) + travel.height / points.height), 0), 1)
        place(NormalizedPoint(x: nx, y: ny))
    }

    func sendJoystickClick() {
        // A click's own mouse-up would let go of a locked button and leave Dragging lit, so the tap ends the drag.
        guard !isDragLocked else { return toggleDragLock() }
        pointerClicks += 1
        place(remoteCursor)
        // The Mac's mouse may have moved since: the click goes where the phone draws the pointer.
        model.send(.mouseMove(to: remoteCursor))
        model.send(.mouseDown(button: .left))
        model.send(.mouseUp(button: .left))
    }

    func sendJoystickRightClick() {
        pointerClicks += 1
        place(remoteCursor)
        model.send(.mouseMove(to: remoteCursor))
        model.send(.mouseDown(button: .right))
        model.send(.mouseUp(button: .right))
    }

    func sendKey(keyCode: UInt16, modifiers: Modifiers = []) {
        model.press(keyCode: keyCode, modifiers: modifiers)
    }

    func compactKeyButton(
        icon: String,
        keyCode: UInt16,
        large: Bool = false,
        action: (() -> Void)? = nil
    ) -> some View {
        compactCapButton(icon: icon, large: large) { (action ?? { sendKey(keyCode: keyCode) })() }
    }

    @ViewBuilder
    func compactCapButton(icon: String, filled: Bool = false, large: Bool = false, action: @escaping () -> Void) -> some View {
        let size = large ? CGSize(width: 54, height: 42) : CGSize(width: 40, height: 32)
        let glyph: CGFloat = large ? 18 : 14
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: action) {
            if filled {
                Image(systemName: icon)
                    .font(.system(size: glyph, weight: .bold))
                    .foregroundStyle(ColorPalette.onInk)
                    .frame(width: size.width, height: size.height)
                    .glassSurface(in: shape, interactive: true, tint: .white.opacity(0.85))
            } else {
                // Yields width on a narrow phone: the keyboard bar's key row adds up to more than a 402pt screen with every key at full size, and a row wider than the screen drags the header pill's buttons off both edges.
                Image(systemName: icon)
                    .font(.system(size: glyph, weight: .semibold))
                    .frame(minWidth: large ? size.width : 28, idealWidth: size.width, maxWidth: size.width, minHeight: size.height, maxHeight: size.height)
                    .glassSurface(in: shape, interactive: true)
            }
        }
        .buttonStyle(RailButtonStyle(scale: 0.86, haptic: true))
    }
}
