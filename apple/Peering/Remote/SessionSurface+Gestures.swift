import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SessionSurface {
    // MARK: - Gestures

    var gestures: some View {
        CanvasGestureView(
            onTouchDown: { point in
                guard let normalized = normalized(point) else { return }
                remoteCursor = normalized
                model.send(.mouseMove(to: normalized))
                model.send(.mouseDown(button: .left))
            },
            onCursorMove: { moveCursor(by: $0) },
            onDragBegin: { beginHoldDrag() },
            onDragEnd: { endHoldDrag() },
            onTouchUp: { point in
                guard let normalized = normalized(point) else { return }
                remoteCursor = normalized
                model.send(.mouseMove(to: normalized))
                model.send(.mouseUp(button: .left))
            },
            onSecondaryClick: { point in
                guard let normalized = normalized(point) else { return }
                remoteCursor = normalized
                model.send(.mouseMove(to: normalized))
                model.send(.mouseDown(button: .right))
                model.send(.mouseUp(button: .right))
            },
            onHover: { point in
                guard let normalized = normalized(point) else { return }
                remoteCursor = normalized
                model.send(.mouseMove(to: normalized))
            },
            onScroll: { translation in
                // Pixels, the unit of the host's wheel event (`units: .pixel`). See `ScrollNotch`.
                model.send(.scroll(
                    dx: Double(translation.width) * ScrollNotch.pixelsPerPoint,
                    dy: Double(translation.height) * ScrollNotch.pixelsPerPoint
                ))
            },
            onZoom: { factor, centre in
                // A pinch takes the picture from any transition in flight, or the two fight the fingers.
                cancelTransition()
                let result = CanvasViewport.pinched(
                    zoom: zoom, pan: pan, factor: factor, centre: centre, canvas: canvasSize
                )
                pan = result.pan
                zoom = result.zoom
                isPinchingPicture = true
                releaseCaretFollow()
            },
            onPinchEnded: {
                isPinchingPicture = false
                logPictureState("pinch ended")
                settlePanIntoRange()
            },
            onPanCanvas: { translation in
                cancelTransition()
                releaseCaretFollow()
                let moved = CGSize(width: pan.width + translation.width, height: pan.height + translation.height)
                // Clamped only once the fingers lift: near 1x the allowed range shrinks to nothing, and clamping mid-pinch snapped the picture to the centre under the fingers.
                pan = isPinchingPicture ? moved : clampedPan(moved)
            },
            onSizeChange: { size in
                canvasSize = size
                logPictureState("canvas resized")
                // A turn of the phone changes how far the picture may be panned, and a pan kept from the other orientation left it off the new frame.
                settlePanIntoRange()
            },
            interactionMode: interactionMode,
            // The drawn scale, not `zoom` alone: `scalesToFill` enlarges without moving `zoom`. A hundredth of slack so a return to 1.0 counts as fitted.
            isZoomed: effectiveZoom > 1.01,
            blockedRegions: blockedRegions,
            isMosaicShowing: model.isShowingMosaic,
            onMosaicTap: { point in
                // The arrangement being drawn, not the Mac's answer, which after a reorder still names the old one. See ``shownMosaicLayout``.
                guard let layout = shownMosaicLayout,
                      let normalized = normalized(point),
                      let index = MosaicGrid.tileIndex(at: normalized, in: layout)
                else { return }
                openMosaicTile(index, in: layout)
            },
            onMosaicLift: { point in
                guard let index = mosaicSlot(at: point) else { return }
                withAnimation(Motion.tap) {
                    heldTile = index
                    targetTile = index
                    heldPoint = point
                }
            },
            onMosaicDrag: { point in
                guard heldTile != nil else { return }
                // A drag over a gap keeps the last slot, or the highlight blinks at every seam.
                heldPoint = point
                guard let index = mosaicSlot(at: point), index != targetTile else { return }
                withAnimation(Motion.tap) { targetTile = index }
            },
            onMosaicDrop: { dropHeldTile() },
            onPictureTap: {
                if statusBarExpanded { collapseStatusBar() }
                // An open panel no longer swallows the tap: the picture stays usable under it, and the panel is closed by its handle.
                return false
            },
            onMultiFingerSwipe: { swipe in
                for command in swipe.commands(spaces: model.catalog?.spaceInfo) { model.send(command) }
            }
        )
        .ignoresSafeArea()
        .transaction { $0.disablesAnimations = true }
    }

    func mosaicSlot(at point: CGPoint) -> Int? {
        guard let layout = shownMosaicLayout, let normalized = normalized(point) else {
            return nil
        }
        return MosaicGrid.tileIndex(at: normalized, in: layout)
    }

    /// One ask at the end rather than per slot: re-asking on every seam crossed rebuilds the Mac's canvas several times a second.
    func dropHeldTile() {
        let from = heldTile
        let to = targetTile

        // Drawn at once from the client's own arrangement: drawn from the Mac's answer, the outline vanished and the tiles reordered a moment later. See ``shownMosaicLayout``.
        withAnimation(Motion.settle) {
            heldTile = nil
            targetTile = nil
            heldPoint = nil
            if let from, let to, from != to {
                model.moveMosaicTile(from: from, to: to)
            }
        }
    }

    /// The ask goes out at the tap and the hero transition only shows it, so an interrupted transition is never a tap that did nothing, and the Mac builds the stream during the animation.
    func openMosaicTile(_ index: Int, in layout: MosaicLayout) {
        guard layout.tiles.indices.contains(index) else { return }

        // A tile whose window is not in the catalogue is a card for a closed window. Asking for it got no picture, and the transition left the arrangement magnified with nothing coming.
        guard model.catalog?.descriptor(for: layout.tiles[index].source) != nil else { return }

        // So is a tile already answered with nothing: a window ScreenCaptureKit lists but will not render. See ``MacSession/sourcesThatOpenedNothing``.
        let sourceID = layout.tiles[index].source.stableID
        guard !model.sourcesThatOpenedNothing.contains(sourceID) else { return }

        guard let anchor = windowAnchor(in: layout, sourceID: sourceID),
              let target = tileOpeningTransform(index, in: layout)
        else {
            model.focusMosaicTile(layout.tiles[index].source)
            return
        }

        beginHeroTransition(
            to: sourceID,
            target: target,
            carry: HeroCarry(
                carriesOutOfArrangement: true,
                frozenAnchor: anchor,
                frozenSize: layout.canvas
            )
        )
        // Kept for the way back: the Mac takes about 1.25 s to rebuild the canvas. See ``VideoRenderer/mosaicSnapshot``.
        model.renderer.rememberMosaicSnapshot()

        model.focusMosaicTile(layout.tiles[index].source)
        watchTileOpening(sourceID)
    }

    /// Three seconds, not 1.2: a window on another desktop waits for the Mac to switch there first, and a tile that misses this is dead until the arrangement is rebuilt.
    func watchTileOpening(_ sourceID: String) {
        model.tileOpeningWatch?.cancel()
        model.tileOpeningWatch = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            // Only a picture with this source's name on it is an answer.
            guard model.picture?.sourceID == sourceID else {
                model.sourcesThatOpenedNothing.insert(sourceID)
                animateBackToMosaic()
                return
            }
        }
    }

    var blockedRegions: [CGRect] {
        // The panel's region is only real while a panel is open: its view reports once more while it fades out, after the region was cleared.
        var regions = chromeFrames.filter { $0.key != .panel || openPanel != nil }.map(\.value)
        // A modal owns the whole screen: a tap on the pairing prompt must not reach the Mac.
        switch model.phase {
        case .connecting, .handshaking, .confirming:
            regions.append(CGRect(origin: .zero, size: canvasSize))
        default:
            break
        }
        return regions
    }

    /// Lets a pan bring a desktop corner out from under the rails and notch. Measured from the reported chrome frames: computing it from the rail's nominal width missed the safe-area inset the rails sit inside (121 points, not 62). Only added to an axis that already overflows, or a drag shows the backdrop.
    var panMargin: CGSize {
        CanvasViewport.chromeMargin(
            chromeFrames.filter { $0.key != .panel }.map(\.value),
            canvas: canvasSize,
            gap: ChromeMetrics.edgeInset * 2
        )
    }

    var panLimit: CGSize {
        guard canvasSize.width > 0, canvasSize.height > 0 else { return .zero }
        return CanvasViewport.panLimit(
            canvas: canvasSize,
            picture: CanvasGeometry.videoRect(bounds: canvasSize, pixelSize: model.capturePixelSize).size,
            effectiveZoom: effectiveZoom,
            margin: panMargin
        )
    }

    func clampedPan(_ proposed: CGSize) -> CGSize {
        CanvasViewport.clamped(proposed, to: panLimit)
    }

    func normalized(_ point: CGPoint) -> NormalizedPoint? {
        CanvasGeometry.normalized(
            point: point,
            bounds: canvasSize,
            pixelSize: model.capturePixelSize,
            zoom: effectiveZoom,
            pan: pan
        )
    }
}
