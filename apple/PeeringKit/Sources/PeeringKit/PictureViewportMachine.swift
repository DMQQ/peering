import CoreGraphics

/// Every decision about where the remote picture sits on the phone, with no view in the way.
///
/// What the fingers chose (`user`) is kept apart from what a sheet or the keyboard adds (`lift`): the picture is drawn at
/// the first minus the second. Both chase their targets with springs that take a new target on with the speed already
/// gathered, so a sheet that changes under a zoom, or a pinch that ends while the sheet is still sliding, bends the
/// motion instead of cutting it off. Nothing is remembered from an earlier call that the screen as it is now could not say.
public struct PictureViewportMachine: Equatable, Sendable {
    public internal(set) var scene = Scene.empty
    public internal(set) var isPinching = false
    /// Apart from the live picture: it runs on the same clock and nothing else touches it.
    public internal(set) var still: PictureStill?

    var zoomSpring = SpringChase(value: 1)
    var acrossSpring = SpringChase(value: 0)
    var downSpring = SpringChase(value: 0)
    var liftSpring = SpringChase(value: 0)
    /// Where the fingers' viewport is headed when something other than a finger is moving it.
    var goal: PictureViewport?
    var caret: CaretState?
    /// The fingers moved the picture while something covered it: what they chose is what they saw, lift included.
    var chosenUnderCover = false

    struct CaretState: Equatable, Sendable {
        /// Where the picture was before following began: what the end of it gives back.
        /// The user moved the picture since: it stays where they put it until the keyboard closes.
        var isReleased = false
    }

    static let settleResponse = 0.3
    static let liftResponse = 0.34
    /// Tuned on typing replayed from Chrome and TextEdit: at a shorter period the speed rose and fell with each keystroke.
    static let caretResponse = 0.6

    public init() {}

    public init(scene: Scene) {
        self.scene = scene
    }

    /// What the fingers chose, before the lift.
    public var user: PictureViewport {
        PictureViewport(
            zoom: CGFloat(zoomSpring.value),
            pan: CGSize(width: acrossSpring.value, height: downSpring.value)
        )
    }

    public var lift: CGFloat { CGFloat(liftSpring.value) }

    /// What is drawn.
    public var drawn: PictureViewport {
        let user = user
        return PictureViewport(zoom: user.zoom, pan: CGSize(width: user.pan.width, height: user.pan.height - lift))
    }

    public var isFollowingCaret: Bool { caret != nil }
    public var caretIsReleased: Bool { caret?.isReleased == true }

    /// Where a move that is not the fingers' is going, for judging the next caret against it rather than against a picture that lags.
    public var caretGoal: PictureViewport? { caret == nil ? nil : goal }

    public var isMoving: Bool {
        still?.hasArrived == false || goal != nil || abs(Double(liftTarget) - liftSpring.value) > 0.01 || abs(liftSpring.velocity) > 0.1
    }

    /// Where a fitted picture is drawn at rest right now: the middle, or above what covers the bottom.
    public var fittedRest: PictureViewport {
        PictureViewport(zoom: 1, pan: CGSize(width: 0, height: -scene.fittedLift(zoom: 1)))
    }

    /// How far the cover asks the picture to rise from where the fingers left it, or from where a change of zoom will leave it.
    /// Trap: asked of each zoom on the way back to the fit, the lift threw a still zoomed picture up clear of the cover and then let it down.
    var liftTarget: CGFloat {
        guard let goal, goal.zoom != user.zoom else { return liftAsked(of: user) }
        return liftAsked(of: goal)
    }

    /// None while the caret is followed: that places the picture itself.
    func liftAsked(of viewport: PictureViewport) -> CGFloat {
        caret == nil ? scene.lift(for: viewport) : 0
    }

    /// Advances by `seconds`. Returns whether anything is still moving, so the caller can stop its clock.
    @discardableResult
    public mutating func tick(by seconds: Double) -> Bool {
        still?.step(by: seconds)
        if let goal, !isPinching {
            let response = caret == nil ? Self.settleResponse : Self.caretResponse
            zoomSpring.step(toward: Double(goal.zoom), by: seconds, response: response)
            acrossSpring.step(toward: Double(goal.pan.width), by: seconds, response: response)
            downSpring.step(toward: Double(goal.pan.height), by: seconds, response: response)
            if zoomSpring.hasSettled(at: Double(goal.zoom), within: 0.001),
               acrossSpring.hasSettled(at: Double(goal.pan.width), within: 0.25),
               downSpring.hasSettled(at: Double(goal.pan.height), within: 0.25) {
                place(goal)
            }
        }
        // Held while the fingers are down: the lift follows the zoom, so it would pull the picture out from under them.
        guard !isPinching else { return isMoving }
        let target = Double(liftTarget)
        liftSpring.step(toward: target, by: seconds, response: Self.liftResponse)
        if liftSpring.hasSettled(at: target, within: 0.25) { liftSpring.jump(to: target) }
        return isMoving
    }

    /// Puts the fingers' viewport somewhere outright, taking it from any move in progress.
    public mutating func place(_ viewport: PictureViewport) {
        goal = nil
        zoomSpring.jump(to: Double(viewport.zoom))
        acrossSpring.jump(to: Double(viewport.pan.width))
        downSpring.jump(to: Double(viewport.pan.height))
    }
}
