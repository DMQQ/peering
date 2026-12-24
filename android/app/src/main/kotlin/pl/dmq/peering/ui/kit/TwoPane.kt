package pl.dmq.peering.ui.kit

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.width
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.theme.PeeringColors

private const val NARROW_PANE = 360f
private const val WIDE_PANE = 480f
private const val PANE_SHARE = 0.42f

/** A tablet or an unfolded phone ([roomy]) has room for a sidebar that grows with the window. */
internal fun listPaneWidth(windowDp: Int, roomy: Boolean): Float =
    if (roomy) (windowDp * PANE_SHARE).coerceIn(NARROW_PANE, WIDE_PANE) else NARROW_PANE

/** The width of the list beside a detail on a wide window. */
@Composable
fun rememberListPaneWidth(): Dp {
    val window = LocalConfiguration.current
    return listPaneWidth(window.screenWidthDp, roomy = window.smallestScreenWidthDp >= WidthClass.MEDIUM_FROM_DP).dp
}

/** A list beside its detail on a wide window, split by a hairline. With no [detail] the right pane shows [empty]. */
@Composable
fun TwoPane(
    list: @Composable () -> Unit,
    detail: (@Composable () -> Unit)?,
    empty: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    detailModifier: Modifier = Modifier,
) {
    Row(modifier.fillMaxSize()) {
        Box(Modifier.width(rememberListPaneWidth()).fillMaxHeight()) { list() }
        VerticalDivider(color = PeeringColors.hairline)
        Box(Modifier.weight(1f).fillMaxHeight().then(detailModifier), contentAlignment = Alignment.Center) {
            if (detail != null) detail() else empty()
        }
    }
}
