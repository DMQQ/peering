package pl.dmq.peering.feature.remote

import android.view.SurfaceView
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.viewinterop.AndroidView
import kotlin.math.roundToInt

/** The picture, hosted in a SurfaceView, placed by the presenter's viewport, with the gestures made on it. */
@Composable
fun RemoteCanvas(
    presenter: RemoteCanvasPresenter,
    surface: SurfaceListener,
    pictureView: PictureViewHolder,
    /** What a screen reader says the picture is. */
    description: String,
    modifier: Modifier = Modifier,
) {
    val state by presenter.state.collectAsState()
    val haptics = LocalHapticFeedback.current
    val density = LocalDensity.current.density.toDouble()
    FrameClock(presenter, state.moving)
    Box(
        modifier = modifier
            .clipToBounds()
            .onSizeChanged { presenter.onCanvasSized(it.width / density, it.height / density) }
            .pictureGestures(presenter) { haptics.performHapticFeedback(HapticFeedbackType.LongPress) }
            .semantics {
                contentDescription = description
                role = Role.Image
            },
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    scaleX = state.zoom.toFloat()
                    scaleY = state.zoom.toFloat()
                    translationX = (state.panX * density).toFloat()
                    translationY = (state.panY * density).toFloat()
                },
        ) {
            state.picture?.let { PictureSurface(it, density, surface, pictureView) }
        }
    }
}

/** Runs the viewport's springs a frame at a time while they have somewhere to go. */
@Composable
private fun FrameClock(presenter: RemoteCanvasPresenter, moving: Boolean) {
    LaunchedEffect(presenter, moving) {
        if (!moving) return@LaunchedEffect
        var last = withFrameNanos { it }
        while (presenter.state.value.moving) {
            val now = withFrameNanos { it }
            presenter.tick((now - last) / NANOS_PER_SECOND)
            last = now
        }
    }
}

@Composable
private fun PictureSurface(fit: CanvasRect, density: Double, surface: SurfaceListener, pictureView: PictureViewHolder) {
    AndroidView(
        modifier = Modifier.placedAt(fit, density),
        factory = { context ->
            SurfaceView(context).apply {
                holder.addCallback(PictureSurfaceCallback(surface))
                pictureView.view = this
            }
        },
        onRelease = { if (pictureView.view === it) pictureView.view = null },
    )
}

private fun Modifier.placedAt(rect: CanvasRect, density: Double): Modifier = layout { measurable, constraints ->
    val width = (rect.width * density).roundToInt()
    val height = (rect.height * density).roundToInt()
    val placeable = measurable.measure(Constraints.fixed(width, height))
    layout(constraints.maxWidth, constraints.maxHeight) {
        placeable.place((rect.left * density).roundToInt(), (rect.top * density).roundToInt())
    }
}

private const val NANOS_PER_SECOND = 1_000_000_000.0
