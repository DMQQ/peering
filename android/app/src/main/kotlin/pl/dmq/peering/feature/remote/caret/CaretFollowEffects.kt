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
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.ChromeMetrics
import pl.dmq.peering.feature.remote.RemoteCanvasPresenter
import pl.dmq.peering.session.screen.viewport.CaretFollow
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.wire.NormalizedPoint

/** What decides whether following applies right now. */
internal class CaretConditions(
    val enabled: Boolean,
    val keyboardShown: Boolean,
    val pillExpanded: Boolean,
    val mosaic: Boolean,
    /** The computer's screen width in points. */
    val pointWidth: Double,
)

/**
 * Answers each caret report once it has settled (a jump waits to see the caret stay), and stops following when the
 * keyboard closes. A picture the person moved is left where they put it until they ask to follow again.
 */
@Composable
internal fun CaretFollowEffects(canvas: RemoteCanvasPresenter, area: TypingArea, caret: NormalizedPoint?, conditions: CaretConditions) {
    val density = LocalDensity.current.density.toDouble()
    val visible = area.visible(ChromeMetrics.edgeInset.value.toDouble(), density)
    var followed by remember { mutableStateOf<NormalizedPoint?>(null) }
    val released = canvas.state.value.caretReleased
    LaunchedEffect(caret, visible, conditions.keyboardShown, conditions.pillExpanded, released) {
        if (!conditions.enabled || !conditions.keyboardShown || conditions.pillExpanded || conditions.mosaic) return@LaunchedEffect
        if (caret == null || visible == null || released) return@LaunchedEffect
        delay(CaretFollow.delayMillis(caret, followed, canvas.picture.machine.isFollowingCaret))
        followed = caret
        canvas.followCaret(caret, conditions.pointWidth, visible)
    }
    // The computer clears the caret when focus moves: the next field's caret is followed at once, not waited out as a jump.
    LaunchedEffect(caret == null) { if (caret == null) followed = null }
    LaunchedEffect(conditions.keyboardShown) {
        if (conditions.keyboardShown) return@LaunchedEffect
        followed = null
        canvas.endCaretFollow()
    }
}

/** The button above the keyboard bar that takes the caret up again after the person moved the picture. Empty while following. */
@Composable
internal fun FollowCursorButton(modifier: Modifier = Modifier) {
    val follow = LocalCaretResume.current ?: return
    Row(
        modifier = modifier
            .padding(end = ChromeMetrics.edgeInset, bottom = ChromeMetrics.panelGap)
            .height(40.dp)
            .sessionSurface(PillShape)
            .tappable(follow)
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
