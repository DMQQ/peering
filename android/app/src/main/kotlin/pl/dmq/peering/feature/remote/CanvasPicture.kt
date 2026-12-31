package pl.dmq.peering.feature.remote

import pl.dmq.peering.session.screen.viewport.CanvasGeometry
import pl.dmq.peering.session.screen.viewport.CaretFollow
import pl.dmq.peering.session.screen.viewport.CanvasViewport
import pl.dmq.peering.session.screen.viewport.PictureViewport
import pl.dmq.peering.session.screen.viewport.PictureViewportMachine
import pl.dmq.peering.session.screen.viewport.PointerFollow
import pl.dmq.peering.session.screen.viewport.ViewPoint
import pl.dmq.peering.session.screen.viewport.ViewRect
import pl.dmq.peering.session.screen.viewport.ViewSize
import pl.dmq.peering.session.screen.viewport.ViewportScene
import pl.dmq.peering.wire.NormalizedPoint
import pl.dmq.peering.wire.NormalizedRect

/** What the screen around the picture does to it, in dp of the canvas. */
data class Surroundings(
    val topInset: Double = 0.0,
    /** Where a sheet or the keyboard bar starts, or null when nothing covers the bottom. */
    val coverTop: Double? = null,
    val restingGap: Double? = null,
    val chrome: List<ViewRect> = emptyList(),
    /** The share of each side left empty around a fitted picture. */
    val inset: Double = 0.0,
)

/** The picture on the canvas: its shape, its surroundings, and the viewport machine that places it. */
class CanvasPicture {
    val machine = PictureViewportMachine()
    var canvas = ViewSize.ZERO
        private set
    private var pixels: ViewSize? = null
    private var surroundings = Surroundings()

    private val baseScale: Double get() = 1 - surroundings.inset * 2

    /** The scale and offset the picture is drawn with. */
    val effective: PictureViewport get() = machine.drawn.let { PictureViewport(it.zoom * baseScale, it.pan) }

    val isZoomed: Boolean get() = effective.zoom > CanvasViewport.FITTED_LIMIT

    fun sized(size: ViewSize) {
        canvas = size
        update()
    }

    fun surround(next: Surroundings) {
        surroundings = next
        update()
    }

    /** A picture that does not survive is fitted afresh, already above whatever covers the bottom. */
    fun pictureChanged(next: ViewSize?, survives: Boolean) {
        pixels = next
        update()
        if (!survives) machine.jumpToFit(PictureViewportMachine.LiftOnReset.AT_ONCE)
    }

    fun follow(caret: NormalizedPoint, pointWidth: Double, visible: ViewRect) {
        val follow = CaretFollow(canvas, pixels, pointWidth, baseScale, visible)
        follow.viewport(caret, machine.drawn, machine.caretGoal)?.let(machine::follow)
    }

    /** Slides a zoomed picture after a steered pointer, leaving alone one that already shows it: a pan ends the caret's following. */
    fun follow(pointer: NormalizedPoint, visible: ViewRect) {
        if (machine.isPinching) return
        val travel = PointerFollow(canvas, pixels, baseScale, visible).travel(pointer, machine.drawn)
        if (travel != ViewSize.ZERO) machine.pan(travel)
    }

    private fun update() {
        val margin = CanvasViewport.chromeMargin(surroundings.chrome, canvas, MARGIN_GAP)
        machine.update(
            ViewportScene(canvas, pixels, baseScale, surroundings.topInset, surroundings.coverTop, surroundings.restingGap, margin),
        )
    }

    fun normalized(point: ViewPoint): NormalizedPoint? = CanvasGeometry.normalized(point, canvas, pixels, effective)

    fun point(of: NormalizedPoint): ViewPoint? = pixels?.let { CanvasGeometry.point(of, canvas, it, effective) }

    fun anchor(pointer: NormalizedPoint): ViewPoint = CanvasGeometry.zoomAnchor(pointer, canvas, pixels, effective)

    /** A finger's travel as a share of the computer's screen. */
    fun share(delta: ViewSize): ViewSize = CanvasGeometry.normalizedTravel(delta, canvas, pixels, effective.zoom)

    fun fitted(): CanvasRect? {
        if (pixels == null || canvas.width <= 0 || canvas.height <= 0) return null
        return CanvasGeometry.videoRect(canvas, pixels).let { CanvasRect(it.left, it.top, it.width, it.height) }
    }

    fun shown(): CanvasRect? {
        if (pixels == null) return null
        val rect = CanvasGeometry.rect(NormalizedRect(0.0, 0.0, 1.0, 1.0), canvas, pixels, effective) ?: return null
        return CanvasRect(rect.left, rect.top, rect.width, rect.height)
    }

    private companion object {
        const val MARGIN_GAP = 16.0
    }
}
