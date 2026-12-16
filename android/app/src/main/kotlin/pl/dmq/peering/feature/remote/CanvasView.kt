package pl.dmq.peering.feature.remote

import pl.dmq.peering.session.video.PictureIdentity
import pl.dmq.peering.wire.NormalizedPoint
import pl.dmq.peering.wire.PixelSize

/** Where the picture sits on the canvas: the canvas size, the picture's shape and identity, and the zoom and pan over them. */
internal class CanvasView {
    var canvas: CanvasSize? = null
        private set
    var viewport = CanvasViewport()
        private set
    private var picture: PixelSize? = null
    private var pictureIdentity: PictureIdentity? = null

    /** Called when a gesture or the zoom wheel moved the picture, as opposed to the app placing it. */
    var onMovedByPerson: (() -> Unit)? = null

    /** Takes a new canvas size and keeps the pan inside it; false when the size is the one already held. */
    fun sized(size: CanvasSize): Boolean {
        if (size == canvas) return false
        canvas = size
        viewport = viewport.pannedBy(0.0, 0.0, size)
        return true
    }

    /**
     * Takes the picture now on screen. Returns whether the zoom survives it: it does for the same source at the same
     * shape, only encoded larger or smaller, and not for another source or shape, which the caller then fits again.
     */
    fun pictureChanged(next: PixelSize?, identity: PictureIdentity?): Boolean {
        val before = pictureIdentity
        picture = next
        pictureIdentity = identity
        val change = if (before != null && identity != null) before.change(identity) else PictureIdentity.Change.Replaced
        if (change == PictureIdentity.Change.Resized) viewport = viewport.pannedBy(0.0, 0.0, canvas ?: CanvasSize(1.0, 1.0))
        return change != PictureIdentity.Change.Replaced
    }

    fun fitted(): CanvasRect? {
        val size = canvas ?: return null
        val pixels = picture ?: return null
        return aspectFitRect(pixels, size)
    }

    /** Puts the picture at [next] as given: unlike a pan, it may leave the canvas uncovered, which following the caret needs. */
    fun place(next: CanvasViewport) {
        viewport = next
    }

    fun fitToCanvas() {
        viewport = CanvasViewport()
    }

    fun fillCanvas() {
        val size = canvas ?: return
        val fit = fitted() ?: return
        val cover = maxOf(size.width / fit.width, size.height / fit.height)
        viewport = CanvasViewport().zoomedAbout(cover, size.width / 2, size.height / 2, size)
    }

    fun zoomByNotch(notches: Int) {
        val size = canvas ?: return
        viewport = viewport.zoomedAbout(Math.pow(NOTCH_ZOOM, notches.toDouble()), size.width / 2, size.height / 2, size)
        onMovedByPerson?.invoke()
    }

    fun panBy(dx: Double, dy: Double) {
        val size = canvas ?: return
        viewport = viewport.pannedBy(dx, dy, size)
        onMovedByPerson?.invoke()
    }

    fun zoomAndPan(factor: Double, about: CanvasPoint, dx: Double, dy: Double) {
        val size = canvas ?: return
        viewport = viewport.zoomedAbout(factor, about.x, about.y, size).pannedBy(dx, dy, size)
        onMovedByPerson?.invoke()
    }

    /** The picture point under a canvas point, or null while no picture is fitted. */
    fun directPoint(x: Double, y: Double): NormalizedPoint? {
        val fit = fitted() ?: return null
        return viewport.canvasToPicture(x, y, fit)
    }

    private companion object {
        const val NOTCH_ZOOM = 1.03
    }
}
