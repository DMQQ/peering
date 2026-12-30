import PeeringKit
import SwiftUI

/// The surface's side of the picture's viewport: what the screen looks like now, handed to ``PictureViewportMachine``, and the clock that runs it. Every decision is the machine's.
extension SessionSurface {
    /// What a picture covered at the bottom rests on: the sheet's gap, or none for the keyboard bar, which centres it in the room left.
    static let pictureRestGap: CGFloat = 8

    /// Changes on every frame of a move. In a body, read it only inside ``FollowsPicture``: anywhere else it rebuilds the whole screen each frame, which froze the zoom to a text field.
    var picture: PictureViewportMachine {
        get { pictureViewport.machine }
        nonmutating set { pictureViewport.machine = newValue }
    }

    var zoom: CGFloat { picture.drawn.zoom }
    var pan: CGSize { picture.drawn.pan }

    /// Where something other than the picture starts at the bottom of the screen: an open sheet, or the keyboard bar.
    private var coverTop: CGFloat? {
        let top = coveringPanelTop ?? (showsKeyboardBar ? restingKeyboardBarTop : nil)
        return top.flatMap { $0 > 0 ? $0 : nil }
    }

    /// How much of the screen's foot is taken, for a message over the picture to centre in what is left.
    var coveredHeight: CGFloat { coverTop.map { max(0, canvasSize.height - $0) } ?? 0 }

    /// Where an open sheet starts. A sheet closing into the trackpad or the keyboard still covers the picture until what replaces it reports itself: a gap of a frame or two would send the picture down and back up.
    /// Never sideways: there a sheet floats over the picture, which stays where it is.
    var coveringPanelTop: CGFloat? {
        guard !deviceIsLandscape else { return nil }
        let handedOver = openPanel == nil && (trackpadIsDue || (model.showKeyboard && !showsKeyboardBar))
        guard openPanel != nil || handedOver else { return nil }
        return restingPanelTop
    }

    /// The line the portrait tray draws between an open sheet and the dock it stands on.
    private static let trayRuleHeight: CGFloat = 1

    /// Where the sheet's top comes to rest, worked out from the dock it stands on.
    /// Trap: a sheet replacing another reports its own height at once and its top still on the way from the old one's. Followed from the Apps tray's top, the picture was thrown up and came back down.
    private var restingPanelTop: CGFloat? {
        guard let panel = chromeFrames[.panel] else { return nil }
        // The foldable's outer display floats the sheet beside the controls, with no dock under it.
        guard !DeviceScene.isBookShaped, let dock = chromeFrames[.dock] else { return panel.minY }
        return dock.minY - Self.trayRuleHeight - panel.height
    }

    /// Where the keyboard bar's top will come to rest. The keyboard's end frame is known as it starts to rise, so the picture moves with it rather than after it; the bar's own top passes through every point on the way.
    var restingKeyboardBarTop: CGFloat {
        guard keyboardOverlap > 0, keyboardBarHeight > 0 else { return keyboardBarTop }
        return canvasSize.height - keyboardOverlap - keyboardBarHeight
    }

    /// Where the picture stops being covered along the top. Upright, an open pill is a short visit that reaches far down it, so the room is held as it was.
    private var pictureRoomTop: CGFloat {
        statusBarExpanded && !deviceIsLandscape ? pictureViewport.scene.roomTop : typingVisibleTop
    }

    var pictureScene: PictureViewportMachine.Scene {
        // The Apps tray is a short visit: the picture stays where it is under it rather than moving away and back.
        // Held until the next sheet reports itself too: resting on the closed tray's frame for a moment threw the picture up, then down.
        let trayFrameLeftOver = appsTrayTop != nil && chromeFrames[.panel]?.minY == appsTrayTop
        let holds = (openPanel == .sources || trayFrameLeftOver) && !deviceIsLandscape
        return PictureViewportMachine.Scene(
            canvas: canvasSize,
            pixelSize: model.capturePixelSize,
            baseScale: pictureBaseScale,
            topInset: SceneInsets.shared.top,
            roomTop: pictureRoomTop,
            coverTop: holds ? pictureViewport.scene.coverTop : coverTop,
            restingGap: holds ? pictureViewport.scene.restingGap : (coveringPanelTop == nil ? nil : Self.pictureRestGap),
            // Held with the rest: the wheel beside the tray widens it, and losing that on close moved a panned picture.
            margin: holds ? pictureViewport.scene.margin : panMargin
        )
    }

    /// The one way the picture's viewport changes: the machine takes the change, and the clock runs it out.
    func movePicture(_ change: (inout PictureViewportMachine) -> Void) {
        change(&picture)
        guard picture.isMoving else { return }
        pictureClock.run { seconds in
            let moving = picture.tick(by: seconds)
            settleTransitionIfArrived()
            return moving
        }
    }

    /// One pinch step on the picture, from the canvas or from the trackpad pad.
    func zoomPicture(by factor: CGFloat, around centre: CGPoint) {
        // A pinch takes the picture from any transition in flight, or the two fight the fingers.
        cancelTransition()
        movePicture { $0.pinch(by: factor, around: centre) }
    }

    func finishPictureZoom() {
        movePicture { $0.endPinch() }
        logPictureState("pinch ended")
    }

    /// Keeps a pointer steered from the phone on screen. Not for a tap, which puts the pointer under the finger, nor for the Mac's own mouse, which would pull the view from under whoever is reading it.
    func followPointer() {
        guard transition == nil, !picture.isPinching, !model.isShowingMosaic else { return }
        let top = typingVisibleTop
        // The dock floats over the picture without moving it, so only the pointer has to keep clear of it.
        let bottom = PictureVisibleArea.bottom(
            canvasHeight: canvasSize.height, coverTop: coverTop, dockTop: chromeFrames[.dock]?.minY, dockIsShowing: showsPortraitDock
        )
        // An open pill can reach below a sheet's top, and a rect of negative height reads as a positive one.
        guard bottom > top else { return }
        let travel = PointerFollow(
            canvas: canvasSize,
            pixelSize: model.capturePixelSize,
            baseScale: pictureBaseScale,
            visible: CGRect(x: 0, y: top, width: canvasSize.width, height: bottom - top)
        ).travel(showing: remoteCursor, at: picture.drawn)
        guard travel != .zero else { return }
        movePicture { $0.pan(by: travel) }
    }

    /// The pad sits over the picture rather than on it, so a pinch there zooms about the Mac's pointer.
    var pointerZoomAnchor: CGPoint {
        CanvasGeometry.zoomAnchor(pointer: remoteCursor, bounds: canvasSize, pixelSize: model.capturePixelSize, zoom: effectiveZoom, pan: pan)
    }

    /// The Reset zoom tile: back to the fit, above whatever covers the bottom.
    func resetPicture() {
        movePicture { $0.reset() }
    }
}
