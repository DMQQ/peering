import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    private static let keyC: UInt16 = 8
    private static let keyV: UInt16 = 9
    private static let keyZ: UInt16 = 6

    /// The actions a pointer is used with, on top of the pad: a held selection, and the three edits that follow it.
    var trackpadActionRow: some View {
        HStack(spacing: 0) {
            RailButton(icon: "cursorarrow.motionlines", label: String(localized: "Dragging"), selected: isDragLocked) { toggleDragLock() }
            RailButton(icon: "doc.on.doc", label: String(localized: "Copy")) { sendKey(keyCode: Self.keyC, modifiers: .command) }
            RailButton(icon: "doc.on.clipboard", label: String(localized: "Paste")) { sendKey(keyCode: Self.keyV, modifiers: .command) }
            RailButton(icon: "arrow.uturn.backward", label: String(localized: "Undo")) { sendKey(keyCode: Self.keyZ, modifiers: .command) }
        }
    }

    /// The button stays down until it is pressed again, so a selection can be stretched across several strokes of the pad.
    func toggleDragLock() {
        if isDragLocked {
            isDragLocked = false
            isPointerPadDragging = false
            model.send(.mouseUp(button: .left))
        } else {
            isDragLocked = true
            isPointerPadDragging = true
            model.send(.mouseMove(to: remoteCursor))
            model.send(.mouseDown(button: .left))
        }
    }

    /// A lock left on when the sheet closes or the session ends would hold the Mac's button down.
    func releaseDragLock() {
        guard isDragLocked else { return }
        toggleDragLock()
    }

    /// A portrait screen has the room under the picture, so the trackpad sheet is already up on arrival. Once: closing it is the user's to keep.
    func openTrackpadOnFirstPortraitArrival(_ phase: ClientSession.Phase) {
        guard phase == .ready, !openedTrackpadOnArrival, !deviceIsLandscape, openPanel == nil, !model.showKeyboard else { return }
        openedTrackpadOnArrival = true
        withAnimation(Motion.settle) { openPanel = .trackpad }
    }
}
