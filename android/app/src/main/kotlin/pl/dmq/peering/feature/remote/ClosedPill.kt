package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.basicMarquee
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import kotlin.math.abs
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.layout.SessionStatsReadout
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** The closed pill: the computer's avatar, its name, and one line that slides when it is wider than the pill. */
@Composable
internal fun ClosedPill(ui: StatusUi, onOpen: () -> Unit, onPullDown: () -> Unit) {
    val name = ui.overlay.hostName ?: stringResource(R.string.remote_computer_fallback)
    Row(
        Modifier.fillMaxWidth().height(ChromeMetrics.pillHeight).tappable(onOpen).pulledDown(onPullDown).padding(start = 10.dp, end = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        ComputerAvatar(ui.wallpaper, ui.overlay, size = 38.dp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(name, style = PeeringText.captionSemibold, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            DetailLine(ui)
        }
        Box(Modifier.size(30.dp).clip(PillShape).background(PeeringColors.ink.copy(alpha = 0.12f)), contentAlignment = Alignment.Center) {
            Icon(AppIcons.expand, contentDescription = stringResource(R.string.remote_pill_open), tint = PeeringColors.muted, modifier = Modifier.size(16.dp))
        }
    }
}

@Composable
private fun DetailLine(ui: StatusUi) {
    val mosaic = ui.mosaicWindows?.let { pluralStringResource(R.plurals.sources_windows, it, it) }
    val caution = when {
        ui.overlay.reconnecting -> stringResource(R.string.remote_reconnecting_short)
        ui.overlay.slowConnection -> stringResource(R.string.remote_slow_short)
        else -> null
    }
    val stats = SessionStatsReadout.line(
        ui.showsPing,
        ui.showsVideoStats,
        ui.overlay.latencyMs?.toDouble(),
        ui.rate.framesPerSecond,
        ui.rate.kilobitsPerSecond,
    )
    Row(Modifier.basicMarquee(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        val title = caution ?: sourceLine(ui.sourceTitle, mosaic)
        if (title != null) {
            Text(title, style = PeeringText.caption2, color = if (caution != null) PeeringColors.caution else PeeringColors.muted, maxLines = 1)
        }
        ui.overlay.path?.let {
            Text(
                pathTitle(it, ui.overlay.movedPath).uppercase(),
                style = PeeringText.caption2.copy(fontWeight = FontWeight.Bold, letterSpacing = 0.5.sp),
                color = PeeringColors.muted,
                modifier = Modifier.clip(PillShape).background(PeeringColors.surface).padding(horizontal = 7.dp, vertical = 3.dp),
            )
        }
        if (stats != null) Text(stats, style = PeeringText.caption2, color = PeeringColors.muted, maxLines = 1)
    }
}

/** Fires as the pull passes the mark, not when the finger lifts. */
@Composable
private fun Modifier.pulledDown(onPull: () -> Unit): Modifier {
    val pull by rememberUpdatedState(onPull)
    return pointerInput(Unit) {
        var travel = Offset.Zero
        var fired = false
        detectDragGestures(
            onDragStart = {
                travel = Offset.Zero
                fired = false
            },
        ) { change, amount ->
            change.consume()
            travel += amount
            if (!fired && travel.y > PULL_DISTANCE.toPx() && travel.y > abs(travel.x)) {
                fired = true
                pull()
            }
        }
    }
}

private val PULL_DISTANCE = 24.dp
