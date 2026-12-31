package pl.dmq.peering.session.screen.viewport

import kotlin.math.abs

/**
 * Every decision about where the remote picture sits on the phone. What the fingers chose ([user]) is kept apart from
 * what a sheet or the keyboard adds ([lift]): the picture is drawn at the first minus the second, both on springs.
 *
 * Mutable and not thread safe: drive it from the UI thread.
 */
class PictureViewportMachine(scene: ViewportScene = ViewportScene()) {
    /** How a hard reset treats what a cover adds: arrive already above it, or uncovered and then rise. */
    enum class LiftOnReset { AT_ONCE, NONE }

    var scene = scene
        private set
    var isPinching = false
        private set

    /** The frozen picture of a switch. It runs on the same clock and nothing else touches it. */
    var still: PictureStill? = null
        private set

    private val zoomSpring = SpringChase(1.0)
    private val acrossSpring = SpringChase(0.0)
    private val downSpring = SpringChase(0.0)
    private val liftSpring = SpringChase(0.0)

    /** Where the fingers' viewport is headed when something other than a finger is moving it. */
    private var goal: PictureViewport? = null
    private var isCaretReleased = false

    /** The fingers moved the picture while something covered it: what they chose is what they saw, lift included. */
    private var chosenUnderCover = false

    var isFollowingCaret = false
        private set
    val caretIsReleased: Boolean get() = isFollowingCaret && isCaretReleased

    /** Where a caret move is going, for judging the next caret against it rather than against a picture that lags. */
    val caretGoal: PictureViewport? get() = goal.takeIf { isFollowingCaret }

    /** What the fingers chose, before the lift. */
    val user: PictureViewport
        get() = PictureViewport(zoomSpring.value, ViewSize(acrossSpring.value, downSpring.value))

    val lift: Double get() = liftSpring.value

    /** What is drawn. */
    val drawn: PictureViewport
        get() = PictureViewport(zoomSpring.value, ViewSize(acrossSpring.value, downSpring.value - liftSpring.value))

    /** Whether the clock still has work: call [tick] each frame while this is true. */
    val isMoving: Boolean
        get() = still?.hasArrived == false || goal != null ||
            abs(liftTarget - liftSpring.value) > 0.01 || abs(liftSpring.velocity) > 0.1

    /** Where a fitted picture is drawn at rest right now: the middle, or above what covers the bottom. */
    val fittedRest: PictureViewport
        get() = PictureViewport(1.0, ViewSize(0.0, 0.0 - scene.lift(PictureViewport())))

    /**
     * How far the cover asks the picture to rise from where the fingers left it, or from where a change of zoom will leave
     * it. Asked of each zoom on the way back to the fit, it threw a still zoomed picture up clear of the cover first.
     */
    private val liftTarget: Double get() = liftAsked(goal?.takeIf { it.zoom != user.zoom } ?: user)

    /** None while the caret is followed: that places the picture itself. */
    private fun liftAsked(viewport: PictureViewport): Double = if (isFollowingCaret) 0.0 else scene.lift(viewport)

    /** Advances by [seconds]. Returns whether anything is still moving, so the caller can stop its clock. */
    fun tick(seconds: Double): Boolean {
        still?.step(seconds)
        stepTowardGoal(seconds)
        // Held while the fingers are down: the lift follows the zoom, so it would pull the picture out from under them.
        if (!isPinching) {
            val target = liftTarget
            liftSpring.step(target, seconds, LIFT_RESPONSE)
            if (liftSpring.hasSettled(target, 0.25)) liftSpring.jump(target)
        }
        return isMoving
    }

    /** Puts the fingers' viewport somewhere outright, taking it from any move in progress. */
    fun place(viewport: PictureViewport) {
        goal = null
        zoomSpring.jump(viewport.zoom)
        acrossSpring.jump(viewport.pan.width)
        downSpring.jump(viewport.pan.height)
    }

    /** The screen changed: a cover came, went or moved, the canvas turned, or the picture took another shape. */
    fun update(new: ViewportScene) {
        val old = scene
        scene = new
        if (old.coverTop != null && new.coverTop == null && chosenUnderCover) {
            // Left to the lift springing away, the picture dropped by all of it from where the fingers had put it.
            chosenUnderCover = false
            downSpring.jump(drawn.pan.height)
            liftSpring.jump(0.0)
            settleIntoRange()
        } else if (!old.sharesPanRange(new)) {
            settleIntoRange()
        }
    }

    /** One pinch step, [factor] relative to the last. The point under the fingers stays under them. */
    fun pinch(factor: Double, centre: ViewPoint) {
        takeOver()
        isPinching = true
        if (scene.coverTop != null) chosenUnderCover = true
        val result = CanvasViewport.pinched(drawn, factor, centre, scene.canvas)
        val pan = scene.centredIfNarrow(result.pan, result.zoom)
        zoomSpring.jump(result.zoom)
        acrossSpring.jump(pan.width)
        downSpring.jump(pan.height + lift)
    }

    fun endPinch() {
        isPinching = false
        adoptLift()
        settleIntoRange()
    }

    /** A drag. Clamped as it goes unless a pinch is on: near 1x the range is nothing, and the picture would snap. */
    fun pan(translation: ViewSize) {
        takeOver()
        if (scene.coverTop != null) chosenUnderCover = true
        val moved = ViewSize(acrossSpring.value + translation.width, downSpring.value + translation.height)
        val zoom = zoomSpring.value
        val end = if (isPinching) scene.centredIfNarrow(moved, zoom) else scene.clamped(moved, zoom)
        acrossSpring.jump(end.width)
        downSpring.jump(end.height)
    }

    /** Back to the fit, above the cover if there is one. */
    fun reset() {
        takeOver()
        chosenUnderCover = false
        val fit = PictureViewport()
        // The lift is at its end from the start and the pan alone travels: two springs of different speeds do not add up to a straight way.
        val down = drawn.pan.height
        val rise = liftAsked(fit)
        liftSpring.jump(rise)
        downSpring.jump(down + rise)
        goal = fit
    }

    /** Another picture arrives: nothing of the last one's viewport belongs to it. */
    fun jumpToFit(mode: LiftOnReset) {
        isFollowingCaret = false
        isPinching = false
        chosenUnderCover = false
        place(PictureViewport())
        liftSpring.jump(if (mode == LiftOnReset.AT_ONCE) liftTarget else 0.0)
    }

    /** Takes the picture to where showing the caret needs it. Ignored after the user has moved the picture. */
    fun follow(target: PictureViewport) {
        if (!isFollowingCaret) {
            isFollowingCaret = true
            isCaretReleased = false
        }
        if (!isCaretReleased) goal = target
    }

    fun resumeCaretFollow() {
        isCaretReleased = false
    }

    /** The keyboard closed, or another picture replaced this one: the zoom stays where it is. */
    fun endCaretFollow() {
        isFollowingCaret = false
    }

    fun moveStill(from: PictureViewport, to: PictureViewport) {
        still = PictureStill(from, to)
    }

    fun holdStill(viewport: PictureViewport) {
        still = PictureStill(viewport, viewport)
    }

    fun dropStill() {
        still = null
    }

    private fun stepTowardGoal(seconds: Double) {
        val target = goal ?: return
        if (isPinching) return
        val response = if (isFollowingCaret) CARET_RESPONSE else SETTLE_RESPONSE
        zoomSpring.step(target.zoom, seconds, response)
        acrossSpring.step(target.pan.width, seconds, response)
        downSpring.step(target.pan.height, seconds, response)
        val arrived = zoomSpring.hasSettled(target.zoom, 0.001) &&
            acrossSpring.hasSettled(target.pan.width, 0.25) &&
            downSpring.hasSettled(target.pan.height, 0.25)
        if (arrived) place(target)
    }

    /** The user moved the picture: following stops until the keyboard closes. */
    private fun takeOver() {
        goal = null
        if (isFollowingCaret) isCaretReleased = true
    }

    /** Takes on what the cover now asks for without moving the picture: the difference goes into what was chosen. */
    private fun adoptLift() {
        if (isFollowingCaret) return
        val drawnHeight = drawn.pan.height
        var next = lift
        // A zoomed picture's lift depends on its pan, which depends on the lift: a few rounds settle it.
        repeat(LIFT_ROUNDS) {
            next = scene.lift(PictureViewport(zoomSpring.value, ViewSize(acrossSpring.value, drawnHeight + next)))
        }
        liftSpring.jump(next)
        downSpring.jump(drawnHeight + next)
    }

    /** Eases the fingers' viewport back inside what the picture allows. */
    private fun settleIntoRange() {
        if (isPinching) return
        val current = goal ?: user
        var pan = scene.clamped(current.pan, current.zoom)
        // Fitted under a cover, the picture is placed by the cover alone.
        if (scene.isFittedUnderCover(current.zoom)) pan = pan.copy(height = 0.0)
        if (pan != current.pan) goal = PictureViewport(current.zoom, pan)
    }

    private companion object {
        const val SETTLE_RESPONSE = 0.3
        const val LIFT_RESPONSE = 0.34
        const val CARET_RESPONSE = 0.6
        const val LIFT_ROUNDS = 4
    }
}
