import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    private static let keyC: UInt16 = 8
    private static let keyV: UInt16 = 9
    private static let keyZ: UInt16 = 6

    /// The actions a pointer is used with, on top of the pad: a held selection, and the three edits that follow it.
    var trackpadActionRow: some View {
        HStack(spacing: 6) {
            trackpadActionButton("cursorarrow.motionlines", String(localized: "Dragging"), selected: isDragLocked) { toggleDragLock() }
            trackpadActionButton("doc.on.doc", String(localized: "Copy")) { sendKey(keyCode: Self.keyC, modifiers: .command) }
            trackpadActionButton("doc.on.clipboard", String(localized: "Paste")) { sendKey(keyCode: Self.keyV, modifiers: .command) }
            trackpadActionButton("arrow.uturn.backward", String(localized: "Undo")) { sendKey(keyCode: Self.keyZ, modifiers: .command) }
        }
    }

    /// Glass, as the dock's buttons are; Dragging takes the state blue over it while it is held.
    private func trackpadActionButton(_ symbol: String, _ title: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                Text(title).font(.footnote.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(selected ? ColorPalette.accent : ColorPalette.ink)
            .frame(maxWidth: .infinity, minHeight: 40)
            .glassSurface(in: Capsule(), interactive: true)
            .overlay { if selected { Capsule().fill(ColorPalette.accent.opacity(0.22)) } }
            .contentShape(Capsule())
        }
        .buttonStyle(RailButtonStyle(haptic: true))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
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

    /// A portrait screen has the trackpad under the picture until its button puts it away: other sheets and the keyboard only replace it for a while.
    var keepsTrackpadUp: Bool { !deviceIsLandscape }

    /// A portrait screen with nothing else up is about to show the trackpad.
    var trackpadIsDue: Bool {
        !deviceIsLandscape && !isTrackpadDismissed && openPanel == nil && !model.showKeyboard && !model.isShowingMosaic && !isImmersive
            && model.phase == .ready
    }

    /// Whether a sheet keeps a Mac text field from raising the keyboard. Not the trackpad: it is up all the time in portrait, and tapping a field with it is how typing starts.
    func coversTyping(_ panel: Panel?) -> Bool {
        panel != nil && panel != .trackpad
    }

    /// Whatever closed the last sheet or the keyboard comes back to the trackpad.
    func returnToTrackpad() {
        guard trackpadIsDue else { return }
        withAnimation(Motion.settle) { openPanel = .trackpad }
    }

    /// A portrait screen has the room under the picture, so the trackpad sheet is already up on arrival.
    func openTrackpadOnFirstPortraitArrival(_ phase: ClientSession.Phase) {
        guard phase == .ready, !openedTrackpadOnArrival else { return }
        openedTrackpadOnArrival = true
        returnToTrackpad()
    }
}
