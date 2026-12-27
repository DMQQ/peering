import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SessionSurface {
    func animateBackToMosaic() {
        model.tileOpeningWatch?.cancel()

        let sourceID = model.activeSourceID
        guard let sourceID, let layout = model.mosaicLayout,
              let anchor = windowAnchor(in: layout, sourceID: sourceID),
              let target = mosaicReturnTransform(sourceID: sourceID)
        else {
            model.returnToMosaic()
            return
        }

        beginHeroTransition(
            to: CaptureSource.mosaic(layout).stableID,
            target: target,
            carry: HeroCarry(
                carriesOutOfArrangement: false,
                frozenAnchor: anchor,
                frozenSize: model.capturePixelSize ?? .zero
            )
        )

        model.returnToMosaic()
    }

    /// **The one movement of a picture rather than of the whole live layer.** The frozen layer's content never changes
    /// while it travels, so there is nothing here for a decoder to race.
    func beginHeroTransition(
        to sourceID: String?,
        target: (zoom: CGFloat, pan: CGSize),
        carry: HeroCarry
    ) {
        // **Nothing to animate over means no animation.** A freeze is the frame the live layer is
        // showing at this instant, so it cannot be the wrong tile or the wrong shape, but a layer
        // that has displayed nothing yet has nothing to give, and switching plainly is the honest
        // answer for a picture no one has seen.
        guard model.renderer.freezeCurrentFrame() else { return }

        let base = pictureBaseScale
        let start = PictureViewport(zoom: effectiveZoom, pan: pan)
        let end = PictureViewport(zoom: base * target.zoom, pan: target.pan)

        // The live layer's own resting state for whatever arrives. Safe to write immediately: it
        // is hidden behind the frozen layer for the whole of the transition, so nothing sees it
        // change.
        movePicture { $0.jumpToFit(lift: .none) }

        startTransition(to: sourceID, from: start, to: end, carry: carry)
    }

    /// The least a switch stays blurred, so one the Mac answers at once, a desktop on the same screen, still reads as a change.
    private static let softenedDwell: Duration = .milliseconds(250)

    private func beginPlainTransition(to sourceID: String?, resetZoom: Bool, softens: Bool) {
        // The same rule as a hero: no frozen picture, no transition. A cross-fade from an image
        // nobody froze would put an older picture on screen for the whole of it.
        guard model.renderer.freezeCurrentFrame() else { return }
        let current = PictureViewport(zoom: effectiveZoom, pan: pan)
        var end = current
        if resetZoom {
            // Where a fitted picture rests under an open sheet, not the middle of the screen: the sheet is still up when the next app arrives.
            movePicture { $0.jumpToFit(lift: .atOnce) }
            // Walked to the fit rather than snapped, behind the frozen picture, so the old view eases out as the new one arrives.
            end = PictureViewport(zoom: pictureBaseScale, pan: picture.drawn.pan)
        }
        startTransition(to: sourceID, from: current, to: end, carry: nil)
        guard softens, !reducesMotion, let token = transition?.token else { return }
        transition?.softens = true
        Task { @MainActor in
            try? await Task.sleep(for: Self.softenedDwell)
            guard transition?.token == token else { return }
            transition?.dwelling = false
            endTransitionIfReady()
        }
    }

    /// At the tap that moves to another screen, window or desktop, while the Mac is still answering. A mosaic's hero has its own movement and is left to it.
    func resetViewForSwitch() {
        guard transition?.carry == nil, let sourceID = model.activeSourceID else { return }
        beginPlainTransition(to: sourceID, resetZoom: true, softens: true)
    }

    private func startTransition(to sourceID: String?, from start: PictureViewport, to end: PictureViewport, carry: HeroCarry?) {
        let token = UUID()
        transition = PictureTransition(token: token, targetSourceID: sourceID, carry: carry)
        movePicture { $0.moveStill(from: start, to: end) }
        armTransitionDeadline(token: token)
        settleTransitionIfArrived()
    }

    /// Run by the picture's clock: once the frozen picture is where it was going, the live one may take over.
    func settleTransitionIfArrived() {
        guard var current = transition, !current.settled, picture.still?.hasArrived == true else { return }
        current.settled = true
        transition = current
        if current.carry?.carriesOutOfArrangement == false, let arrangement = model.renderer.mosaicSnapshot {
            model.renderer.hold(arrangement)
            let canvas = CGSize(width: CGFloat(arrangement.width), height: CGFloat(arrangement.height))
            picture.holdStill(at: PictureViewport(zoom: pictureScale.base(pixelSize: canvas, in: canvasSize), pan: .zero))
        }
        endTransitionIfReady()
    }

    /// A transition that never ends leaves the picture frozen for good: the config it is waiting
    /// for can be lost to a network hiccup, or belong to a tile that never opens (though
    /// ``watchTileOpening(_:)`` already answers that one specifically, faster, by putting the
    /// arrangement back). This is the backstop for everything else, past the deadline, the live
    /// layer is shown wherever it currently is rather than left hidden behind a stale snapshot.
    private func armTransitionDeadline(token: UUID) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard transition?.token == token else { return }
            cancelTransition()
        }
    }

    func endTransitionIfReady() {
        guard let transition, transition.settled, !transition.dwelling,
              model.picture?.sourceID == transition.targetSourceID,
              model.isReadyToPlace(of: model.capturePixelSize ?? .zero)
        else { return }
        cancelTransition()
    }

    /// Nothing for a picture a hero transition already targets, ``openMosaicTile(_:in:)`` and
    /// ``animateBackToMosaic()`` have already frozen the right snapshot and are animating it; this
    /// would only interrupt that with a second, motionless freeze of whatever is on screen at the
    /// moment the config happens to land.
    func reactToPictureChange(from previous: PictureIdentity, to current: PictureIdentity) {
        switch previous.change(to: current) {
        case .unchanged:
            return
        case .resized:
            // The magnification is kept, because it is a multiple of the fit, and a lane switch
            // has nothing to do with what the user was looking at. The machine brings the offset
            // inside the range the new picture's shape allows.
            guard transition?.targetSourceID != current.sourceID else {
                endTransitionIfReady()
                return
            }
            beginPlainTransition(to: current.sourceID, resetZoom: false, softens: false)
        case .replaced:
            guard transition?.targetSourceID != current.sourceID else {
                endTransitionIfReady()
                return
            }
            beginPlainTransition(to: current.sourceID, resetZoom: true, softens: true)
        }
    }

    func cancelTransition() {
        guard transition != nil else { return }
        transition = nil
        picture.dropStill()
    }

    /// **Called when the connection leaves `.ready`, because none of it survives the connection it
    /// was measuring.** This view is kept across a drop on purpose, the picture stays up, and the
    /// zoom and the open panel with it, but the transit state does not belong to the picture that
    /// comes back.
    func abandonPictureTransit() {
        cancelTransition()
        heldTile = nil
        targetTile = nil
        heldPoint = nil
    }
}

/// Calls back when a tap asked for another screen, window or desktop; kept out of the surface's own modifier chain, which the compiler cannot type-check any longer.
struct ViewResetWatcher: View {
    let requests: Int
    let onRequest: () -> Void

    var body: some View {
        Color.clear.onChange(of: requests) { onRequest() }
    }
}
