import CoreGraphics

/// What can happen to the picture. Each is one call, and each leaves the machine consistent whatever was moving.
extension PictureViewportMachine {
    /// How a hard reset treats what a cover adds.
    public enum LiftOnReset: Sendable {
        /// The picture arrives already above the cover.
        case atOnce
        /// The picture arrives uncovered and rises, behind whatever is hiding the change.
        case none
    }

    /// The screen changed: a cover came or went or moved, the canvas turned, or the picture took another shape.
    public mutating func update(_ new: Scene) {
        let old = scene
        scene = new
        if old.coverTop != nil, new.coverTop == nil, chosenUnderCover {
            // Left to the lift springing away, the picture dropped by all of it from where the fingers had put it.
            chosenUnderCover = false
            downSpring.jump(to: Double(drawn.pan.height))
            liftSpring.jump(to: 0)
            return settleIntoRange()
        }
        guard !old.sharesPanRange(with: new) else { return }
        settleIntoRange()
    }

    /// One pinch step. The point under the fingers stays under them, in drawn space, whatever the cover adds.
    public mutating func pinch(by factor: CGFloat, around centre: CGPoint) {
        takeOver()
        isPinching = true
        if scene.coverTop != nil { chosenUnderCover = true }
        let current = drawn
        let result = CanvasViewport.pinched(zoom: current.zoom, pan: current.pan, factor: factor, centre: centre, canvas: scene.canvas)
        let pan = scene.centredIfNarrow(result.pan, zoom: result.zoom)
        zoomSpring.jump(to: Double(result.zoom))
        acrossSpring.jump(to: Double(pan.width))
        downSpring.jump(to: Double(pan.height + lift))
    }

    public mutating func endPinch() {
        isPinching = false
        rest(drawnAt: drawn.pan.height)
        settleIntoRange()
    }

    /// Draws the picture `down` from the middle under the lift the cover asks for there: the difference goes into what the fingers chose.
    /// Left for the lift to chase, a picture let go with its bottom edge under a sheet sprang back until that edge was on it.
    private mutating func rest(drawnAt down: CGFloat) {
        let next = liftAsked(drawing: down, zoom: user.zoom, near: lift)
        liftSpring.jump(to: Double(next))
        downSpring.jump(to: Double(down + next))
    }

    /// As `liftAsked(of:)`, for a picture known by where it is drawn.
    private func liftAsked(drawing down: CGFloat, zoom: CGFloat, near current: CGFloat) -> CGFloat {
        caret == nil ? scene.lift(drawing: down, zoom: zoom, near: current) : 0
    }

    /// A drag, or a move asked for in its place. Clamped as it goes unless a pinch is on: near 1x the range shrinks to nothing, and clamping mid-pinch snapped the picture to the middle under the fingers.
    public mutating func pan(by translation: CGSize) {
        takeOver()
        if scene.coverTop != nil { chosenUnderCover = true }
        let zoom = user.zoom
        // A zoomed picture at rest moves as drawn. In a pinch the lift is held, and a fitted picture's does not depend on its pan.
        let movesAsDrawn = !isPinching && scene.isZoomed(zoom)
        let from = movesAsDrawn ? drawn.pan : user.pan
        let moved = CGSize(width: from.width + translation.width, height: from.height + translation.height)
        guard movesAsDrawn else {
            let end = isPinching ? scene.centredIfNarrow(moved, zoom: zoom) : scene.clamped(moved, zoom: zoom)
            acrossSpring.jump(to: Double(end.width))
            downSpring.jump(to: Double(end.height))
            return
        }
        let end = scene.confined(moved, zoom: zoom, from: from.height)
        acrossSpring.jump(to: Double(end.width))
        rest(drawnAt: end.height)
    }

    /// Back to the fit, above the cover if there is one.
    public mutating func reset() {
        takeOver()
        chosenUnderCover = false
        let fit = PictureViewport(zoom: 1, pan: .zero)
        // The lift is at its end from the start, and the pan alone travels: two springs of different speeds do not add up to a straight way.
        let down = drawn.pan.height
        let rise = liftAsked(of: fit)
        liftSpring.jump(to: Double(rise))
        downSpring.jump(to: Double(down + rise))
        goal = fit
    }

    /// Another picture arrives: nothing of the last one's viewport belongs to it.
    public mutating func jumpToFit(lift mode: LiftOnReset) {
        caret = nil
        isPinching = false
        chosenUnderCover = false
        place(PictureViewport(zoom: 1, pan: .zero))
        liftSpring.jump(to: mode == .atOnce ? Double(liftTarget) : 0)
    }

    /// Takes the picture to where showing the caret needs it, from where it is. The first call keeps the viewport to give back.
    public mutating func follow(_ target: PictureViewport) {
        if caret == nil { caret = CaretState() }
        guard caret?.isReleased == false else { return }
        goal = target
    }

    /// The user moved the picture: following stops until the keyboard closes.
    mutating func takeOver() {
        goal = nil
        guard caret != nil else { return }
        caret?.isReleased = true
    }

    /// The button's answer to having moved the picture oneself.
    public mutating func resumeCaretFollow() {
        caret?.isReleased = false
    }

    /// The keyboard closed, or another picture replaced this one: the zoom stays where it is, for the person to reset.
    public mutating func endCaretFollow() {
        caret = nil
    }

    /// Eases the fingers' viewport back inside what the picture allows.
    mutating func settleIntoRange() {
        guard !isPinching else { return }
        let current = goal ?? user
        let pan = scene.isZoomed(current.zoom) ? zoomedPanInRange(current) : fittedPanInRange(current)
        guard pan != current.pan else { return }
        goal = PictureViewport(zoom: current.zoom, pan: pan)
    }

    private func fittedPanInRange(_ current: PictureViewport) -> CGSize {
        var pan = scene.clamped(current.pan, zoom: current.zoom)
        // Fitted again under a cover, the picture is placed by the cover alone: what is left of the pinch's vertical drift would leave it off its rest.
        if scene.isFittedUnderCover(zoom: current.zoom) { pan.height = 0 }
        return pan
    }

    /// The range is on what is drawn, so the pan goes there and back through the lift.
    private func zoomedPanInRange(_ current: PictureViewport) -> CGSize {
        let lifted = liftAsked(of: current)
        let drawnPan = CGSize(width: current.pan.width, height: current.pan.height - lifted)
        let allowed = scene.confined(drawnPan, zoom: current.zoom)
        var pan = CGSize(width: allowed.width, height: current.pan.height)
        if allowed.height != drawnPan.height {
            pan.height = allowed.height + liftAsked(drawing: allowed.height, zoom: current.zoom, near: lifted)
        }
        return pan
    }
}
