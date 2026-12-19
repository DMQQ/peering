package pl.dmq.peering.feature.remote.caret

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import pl.dmq.peering.feature.remote.CanvasRect
import pl.dmq.peering.feature.remote.CanvasViewport
import pl.dmq.peering.wire.NormalizedPoint

/** The canvas as the follower moves it. */
internal interface PictureViewportHost {
    /** Where the picture sits at zoom 1, or null while none is fitted. */
    val fitted: CanvasRect?
    val viewport: CanvasViewport

    /** Puts the picture at [viewport] as given, without pulling it back inside the canvas. */
    fun place(viewport: CanvasViewport)
}

/** What a caret report needs to be judged: where the caret is, how wide the computer's screen is, and what the chrome leaves uncovered. */
internal class CaretInputs(val caret: NormalizedPoint, val pointWidth: Double, val visible: CanvasRect, val pixelsPerDp: Double = 1.0)

/**
 * The picture following the computer's text caret while the keyboard is up. It zooms to readable text once, moves only
 * when the caret nears an edge, glides there with a spring, stops when the person moves the picture themselves, and gives
 * the picture back when the keyboard closes. Main thread only.
 *
 * [inputs] answers null whenever following does not apply right now (switched off, keyboard down, panel open, a pinch in
 * progress); [nowNanos] is the clock the glide's first frame is measured from.
 */
internal class CaretFollower(
    private val host: PictureViewportHost,
    private val nowNanos: () -> Long,
    private val inputs: () -> CaretInputs?,
) {
    private class Following(
        /** The picture as it was before following began: what closing the keyboard gives back. */
        val saved: CanvasViewport,
        var released: Boolean = false,
        /** The caret the picture last answered to, null again when focus moves to another field. */
        var followedCaret: NormalizedPoint? = null,
        /** Where the picture is gliding to or rests. */
        var target: CanvasViewport? = null,
        var ending: Boolean = false,
    )

    private var following: Following? = null
    private var glide: CaretGlide? = null
    private var lastFrameNanos = 0L

    /** True while the picture is moving toward a target and [advance] should be called every frame. */
    var gliding by mutableStateOf(false)
        private set

    /** True once the person moved the picture: it stays where they put it until the keyboard closes or they resume. */
    var released by mutableStateOf(false)
        private set

    /** How long a caret report waits before [follow] answers it. */
    fun settleMillis(caret: NormalizedPoint?): Long =
        CaretFollow.delayMillis(caret, following?.followedCaret, following != null)

    /** The phone's focus moved to another field: its caret is a move to follow at once, not a jump to wait out. */
    fun focusMoved() {
        following?.followedCaret = null
    }

    fun follow() {
        val now = inputs() ?: return
        val state = following
        if (state?.released == true) return
        val fitted = host.fitted ?: return
        val area = CaretFollow(fitted, now.pointWidth, now.visible, now.pixelsPerDp)
        val target = area.viewport(now.caret, host.viewport, heading = state?.target)
        val current = state ?: target?.let { Following(saved = host.viewport).also { created -> following = created } }
        current?.followedCaret = now.caret
        if (target == null || current == null) return
        current.target = target
        current.ending = false
        startGliding()
    }

    /** The person moved the picture: following stops and the picture stays where they put it. */
    fun release() {
        val state = following ?: return
        if (state.released) return
        state.released = true
        released = true
        stopGliding()
    }

    /** The button's answer to having moved the picture oneself: following takes the caret up again from where it is now. */
    fun resume() {
        val state = following ?: return
        if (!state.released) return
        state.released = false
        released = false
        state.followedCaret = null
        follow()
    }

    /** The keyboard closed: the picture goes back to where it was, eased when [animated] and at once when not. */
    fun end(animated: Boolean) {
        val state = following ?: return
        if (state.released) return clear()
        if (!animated) {
            stopGliding()
            host.place(state.saved)
            return clear()
        }
        state.target = state.saved
        state.ending = true
        startGliding()
    }

    /** Another source or shape replaced the picture: its zoom was reset, so there is nothing to give back. */
    fun clear() {
        following = null
        released = false
        stopGliding()
    }

    /** One frame of the glide at [frameNanos]. False once the picture rests on its target. */
    fun advance(frameNanos: Long): Boolean {
        val state = following
        val target = state?.target
        val running = glide
        if (state == null || target == null || running == null || state.released) return stopped()
        val seconds = ((frameNanos - lastFrameNanos).coerceAtLeast(0)) / NANOS_PER_SECOND
        lastFrameNanos = frameNanos
        val step = running.step(target, seconds)
        host.place(step.viewport)
        if (!step.settled) return true
        if (state.ending) following = null
        return stopped()
    }

    private fun stopped(): Boolean {
        stopGliding()
        return false
    }

    private fun startGliding() {
        if (glide == null) {
            glide = CaretGlide(host.viewport)
            lastFrameNanos = nowNanos()
        }
        gliding = true
    }

    private fun stopGliding() {
        glide = null
        gliding = false
    }

    private companion object {
        const val NANOS_PER_SECOND = 1_000_000_000.0
    }
}
