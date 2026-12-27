import CoreGraphics

/// Where a zoomed picture may be drawn. The fingers' pan and the lift only add up to that, so the range is kept on what is seen: kept on the pan alone, it left the top of the picture out of reach above a sheet.
extension PictureViewportMachine.Scene {
    /// Closer than this to the cover's top, the bottom edge counts as on it.
    private static let onCoverTolerance: CGFloat = 0.01

    func isZoomed(_ zoom: CGFloat) -> Bool {
        baseScale * zoom > Self.fittedLimit
    }

    /// Where a cover that hides any of the canvas starts.
    private var cover: CGFloat? {
        coverTop.flatMap { $0 > 0 && $0 < canvas.height ? $0 : nil }
    }

    /// How far the middle of a zoomed picture may be drawn from the canvas's, up and down.
    ///
    /// With the bottom of the screen free this is the canvas's own range, opened as far as it takes to bring the top edge out from under the chrome. Under a cover it is that range, opened until the bottom edge reaches the cover and closed to the room between the chrome and the cover: a picture that fits there stays in it, and a taller one passes the room's edges by as much as it overflows, to the room's middle at most.
    func drawnDownRange(zoom: CGFloat) -> (lowest: CGFloat, highest: CGFloat) {
        let height = drawnHeight(zoom: zoom)
        let restingTop = (canvas.height - height) / 2
        let limit = panLimit(zoom: zoom).height
        let bottom = cover ?? canvas.height
        let top = min(max(roomTop, 0), bottom)
        let clearOfChrome = top - restingTop
        let open = (lowest: -limit, highest: max(limit, clearOfChrome))
        guard cover != nil else { return open }
        let room = bottom - top
        let past = max(0, min(room / 2, height - room))
        let onCover = bottom - height - restingTop
        return (
            lowest: max(min(clearOfChrome, onCover) - past, min(onCover, open.lowest)),
            highest: min(max(clearOfChrome, onCover) + past, open.highest)
        )
    }

    /// A zoomed picture's pan as drawn, held to where it may be. Found further down or up than that, at `current`, it is not pulled back by the move, only kept from going further: a cover or the chrome changes the range under a picture nobody is touching.
    func confined(_ pan: CGSize, zoom: CGFloat, from current: CGFloat? = nil) -> CGSize {
        guard hasCanvas else { return pan }
        let across = panLimit(zoom: zoom).width
        let down = drawnDownRange(zoom: zoom)
        let lowest = min(down.lowest, current ?? down.lowest)
        let highest = max(down.highest, current ?? down.highest)
        return CGSize(
            width: min(max(pan.width, -across), across),
            height: min(max(pan.height, lowest), highest)
        )
    }

    /// `lift(for:)` run backwards: the lift under which the picture is drawn `down` from the canvas's middle and the cover asks for no other.
    /// With the bottom edge on the cover's top every lift draws the same picture, and the one nearest `current` is kept so that nothing has to travel.
    func lift(drawing down: CGFloat, zoom: CGFloat, near current: CGFloat) -> CGFloat {
        guard isZoomed(zoom) else { return fittedLift(zoom: zoom) }
        guard hasCanvas, let cover else { return 0 }
        let covered = canvas.height - cover
        let underCover = (canvas.height + drawnHeight(zoom: zoom)) / 2 + down - cover
        if abs(underCover) < Self.onCoverTolerance { return min(max(current, 0), covered) }
        return underCover > 0 ? covered : 0
    }
}
