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
        adoptLift()
        settleIntoRange()
    }

    /// Takes on what the cover now asks for without moving the picture: the difference goes into what the fingers chose.
    private mutating func adoptLift() {
        guard caret == nil else { return }
        let drawnHeight = drawn.pan.height
        var viewport = user
        var next = lift
        // A zoomed picture's lift depends on its pan, which depends on the lift: a few rounds settle it.
        for _ in 0 ..< 4 {
            viewport.pan.height = drawnHeight + next
            next = scene.lift(for: viewport)
        }
        liftSpring.jump(to: Double(next))
        downSpring.jump(to: Double(drawnHeight + next))
    }

    /// A drag. Clamped as it goes unless a pinch is on: near 1x the range shrinks to nothing, and clamping mid-pinch snapped the picture to the middle under the fingers.
    public mutating func pan(by translation: CGSize) {
        takeOver()
        if scene.coverTop != nil { chosenUnderCover = true }
        let moved = CGSize(width: user.pan.width + translation.width, height: user.pan.height + translation.height)
        let end = isPinching ? scene.centredIfNarrow(moved, zoom: user.zoom) : scene.clamped(moved, zoom: user.zoom)
        acrossSpring.jump(to: Double(end.width))
        downSpring.jump(to: Double(end.height))
    }

    /// Back to the fit, above the cover if there is one.
    public mutating func reset() {
        takeOver()
        chosenUnderCover = false
        goal = PictureViewport(zoom: 1, pan: .zero)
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
        if caret == nil { caret = CaretState(saved: user) }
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

    /// The keyboard closed: the picture goes back to where it was, unless the user moved it since.
    public mutating func endCaretFollow() {
        guard let state = caret else { return }
        caret = nil
        if !state.isReleased { goal = state.saved }
    }

    /// Another picture replaced the one being followed: there is nothing to give back.
    public mutating func abandonCaretFollow() {
        caret = nil
    }

    /// Eases the fingers' viewport back inside what the picture allows.
    mutating func settleIntoRange() {
        guard !isPinching else { return }
        let current = goal ?? user
        var pan = scene.clamped(current.pan, zoom: current.zoom)
        // Fitted again under a cover, the picture is placed by the cover alone: what is left of the pinch's vertical drift would leave it off its rest.
        if scene.isFittedUnderCover(zoom: current.zoom) { pan.height = 0 }
        guard pan != current.pan else { return }
        goal = PictureViewport(zoom: current.zoom, pan: pan)
    }
}
