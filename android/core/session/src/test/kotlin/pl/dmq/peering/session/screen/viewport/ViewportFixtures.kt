package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.fail
import kotlin.math.abs

/** A 400 by 800 canvas with a 16:9 picture fitted to its width: 225 tall, its top at 287.5. */
internal fun scene(cover: Double? = null, gap: Double? = 8.0, canvas: ViewSize = ViewSize(400.0, 800.0)) = ViewportScene(
    canvas = canvas,
    pixelSize = ViewSize(1920.0, 1080.0),
    topInset = 60.0,
    coverTop = cover,
    restingGap = if (cover == null) null else gap,
)

internal fun machine(cover: Double? = null) = PictureViewportMachine(scene(cover))

/** Runs the clock at 60 frames a second until nothing moves, and reports the largest step taken in one frame. */
internal fun PictureViewportMachine.settle(frames: Int = 600): Double {
    var largest = 0.0
    var previous = drawn.pan.height
    repeat(frames) {
        val moving = tick(1.0 / 60)
        largest = maxOf(largest, abs(drawn.pan.height - previous))
        previous = drawn.pan.height
        if (!moving) return largest
    }
    fail("still moving after $frames frames")
    return largest
}

internal fun PictureViewportMachine.bottomEdge(): Double {
    val height = CanvasGeometry.videoRect(scene.canvas, scene.pixelSize).height * scene.baseScale * drawn.zoom
    return (scene.canvas.height + height) / 2 + drawn.pan.height
}

internal fun PictureViewportMachine.pinchAndRelease(factor: Double, x: Double = 200.0, y: Double = 400.0) {
    pinch(factor, ViewPoint(x, y))
    endPinch()
    settle()
}
