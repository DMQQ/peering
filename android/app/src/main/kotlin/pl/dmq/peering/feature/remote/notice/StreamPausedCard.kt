package pl.dmq.peering.feature.remote.notice

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Pause
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.PictureState
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.blockTouches
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.NoticeCardShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** The card over a picture that cannot be trusted. The layer behind takes every touch, so nothing lands on the computer. */
@Composable
internal fun StreamPausedCard(picture: PictureState, onRetry: () -> Unit, onDisconnect: () -> Unit, covered: Dp) {
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.18f)).blockTouches(), contentAlignment = Alignment.Center) {
        Column(
            Modifier.padding(start = 12.dp, end = 12.dp, bottom = covered)
                .widthIn(max = 440.dp).fillMaxWidth().height(172.dp)
                .sessionSurface(NoticeCardShape)
                .padding(18.dp),
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Outlined.Pause, contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.85f), modifier = Modifier.size(20.dp))
                Text(stringResource(R.string.notice_stream_paused), style = PeeringText.headline, color = PeeringColors.ink, maxLines = 1)
            }
            Text(
                stringResource(detail(picture)),
                style = PeeringText.subheadline,
                color = PeeringColors.ink.copy(alpha = 0.65f),
                minLines = 2,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = 8.dp),
            )
            Spacer(Modifier.weight(1f))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                CardButton(R.string.hub_disconnect, AppIcons.close, PeeringColors.containerHighest, onDisconnect, Modifier.weight(1f))
                CardButton(R.string.reconnect_retry_now, AppIcons.refresh, PeeringColors.accent, onRetry, Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun CardButton(title: Int, icon: ImageVector, fill: Color, onClick: () -> Unit, modifier: Modifier) {
    Button(onClick, modifier.height(48.dp), shape = PillShape, colors = ButtonDefaults.buttonColors(containerColor = fill, contentColor = PeeringColors.ink)) {
        Icon(icon, contentDescription = null, modifier = Modifier.size(18.dp))
        Text(stringResource(title), style = PeeringText.subheadlineSemibold, maxLines = 1, modifier = Modifier.padding(start = 6.dp))
    }
}

private fun detail(picture: PictureState): Int = when (picture) {
    PictureState.FAILED -> R.string.notice_no_video
    PictureState.PAUSED -> R.string.overlay_picture_paused
    else -> R.string.notice_opening_video
}
