package pl.dmq.peering.feature.remote.caret

import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.TextFields
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.CanvasRect
import pl.dmq.peering.feature.remote.CanvasViewport
import pl.dmq.peering.feature.remote.ChromeMetrics
import pl.dmq.peering.feature.remote.RemoteCanvasPresenter
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.wire.NormalizedPoint

/** Moves the canvas for the follower, from the presenter that owns it. */
internal class CanvasPictureHost(private val canvas: RemoteCanvasPresenter) : PictureViewportHost {
    override val fitted get() = canvas.view.fitted()
    override val viewport get() = canvas.view.viewport
    override fun place(viewport: CanvasViewport) = canvas.placeViewport(viewport)
}

/** What decides whether following applies right now, read afresh whenever the follower asks. */
internal class CaretConditions(
    val enabled: Boolean,
    val keyboardShown: Boolean,
    val pillExpanded: Boolean,
    val mosaic: Boolean,
    val caret: NormalizedPoint?,
    val pointWidth: Double,
    val pixelsPerDp: Double = 1.0,
) {
    fun inputs(visible: CanvasRect?): CaretInputs? {
        val at = caret ?: return null
        val area = visible ?: return null
        if (!enabled || !keyboardShown || pillExpanded || mosaic) return null
        return CaretInputs(at, pointWidth, area, pixelsPerDp)
    }
}

/** Builds the follower for [canvas], which reads [conditions] each time it is asked, and makes the canvas tell it when a hand moves the picture. */
@Composable
internal fun rememberCaretFollower(canvas: RemoteCanvasPresenter, area: TypingArea, conditions: () -> CaretConditions): CaretFollower {
    val latest = rememberUpdatedState(conditions)
    val gap = with(LocalDensity.current) { ChromeMetrics.edgeInset.toPx().toDouble() }
    return remember(canvas) {
        CaretFollower(CanvasPictureHost(canvas), System::nanoTime) { latest.value().inputs(area.visible(gap)) }.also { follower ->
            canvas.view.onMovedByPerson = follower::release
        }
    }
}

/**
 * Drives the follower: answers each caret report once it has settled (a jump waits to see the caret stay), runs the
 * glide a frame at a time, and gives the picture back when the keyboard closes.
 */
@Composable
internal fun CaretFollowEffects(follower: CaretFollower, area: TypingArea, caret: NormalizedPoint?, keyboardShown: Boolean) {
    val gap = with(LocalDensity.current) { ChromeMetrics.edgeInset.toPx().toDouble() }
    val visible = area.visible(gap)
    LaunchedEffect(caret, visible, keyboardShown) {
        if (!keyboardShown) return@LaunchedEffect
        delay(follower.settleMillis(caret))
        follower.follow()
    }
    LaunchedEffect(caret == null) { if (caret == null) follower.focusMoved() }
    LaunchedEffect(keyboardShown) { if (!keyboardShown) follower.end(animated = true) }
    LaunchedEffect(follower.gliding) {
        while (follower.gliding && follower.advance(withFrameNanos { it })) Unit
    }
}

/** The button above the keyboard bar that takes the caret up again after the person moved the picture. Empty while following. */
@Composable
internal fun FollowCursorButton(modifier: Modifier = Modifier) {
    val follower = LocalCaretFollower.current ?: return
    if (!follower.released) return
    Row(
        modifier = modifier
            .padding(end = ChromeMetrics.edgeInset, bottom = ChromeMetrics.panelGap)
            .height(40.dp)
            .sessionSurface(PillShape)
            .tappable(follower::resume)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Outlined.TextFields, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(18.dp))
        Text(
            stringResource(R.string.remote_follow_cursor),
            style = PeeringText.captionSemibold,
            color = PeeringColors.ink,
            modifier = Modifier.padding(start = 8.dp),
        )
    }
}
