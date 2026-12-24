package pl.dmq.peering.feature.remote

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.pressable
import pl.dmq.peering.ui.kit.rememberDecodedBitmap
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.CaptureSourceDescriptor
import pl.dmq.peering.wire.SpaceDisplay
import pl.dmq.peering.wire.SpaceInfo
import pl.dmq.peering.wire.fromBase64

/** What the desktop rows need to know of the screen: which one the picture shows, and the desktop a tap has asked for. */
internal class DesktopContext(
    val info: SpaceInfo,
    val chosen: CaptureSource?,
    val pending: PendingDesktop?,
    val picking: Boolean,
    val onSwitch: (SpaceDisplay, Int) -> Unit,
)

@Composable
internal fun ScreenChip(name: String, showing: Boolean) {
    Row(
        Modifier
            .background(if (showing) PeeringColors.accent.copy(alpha = 0.25f) else PeeringColors.surface, CircleShape)
            .border(BorderStroke(1.dp, PeeringColors.ink.copy(alpha = if (showing) 0f else 0.15f)), CircleShape)
            .padding(horizontal = 8.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        if (showing) Icon(AppIcons.check, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(11.dp))
        Text(name, style = PeeringText.caption2.copy(fontSize = 10.sp, fontWeight = FontWeight.SemiBold), color = PeeringColors.ink, maxLines = 1)
    }
}

/** A picture, because "which one had my browser" is not answerable by a number. A desktop never visited since the host started has none, and stays empty rather than picturing one that does not exist. */
@Composable
internal fun DesktopTile(
    display: SpaceDisplay,
    index: Int,
    screen: CaptureSourceDescriptor,
    context: DesktopContext,
    height: Dp,
    badge: Int? = null,
) {
    val current = desktopIsCurrent(display, index, context.pending)
    // While picking a mosaic the mark is on the desktop its screen is on, which the mosaic will show.
    val live = if (context.picking) badge != null && current else desktopIsLive(screen.source == context.chosen, display, index, context.pending)
    val preview = display.preview(index)
    val picture by rememberDecodedBitmap(preview?.let { "desktop:${display.displayId}-$index:${it.jpegBase64.hashCode()}" }) { preview?.jpegBase64?.fromBase64() }
    val width = height * desktopShape(display, index, screen)
    val title = if (live) stringResource(R.string.sources_desktop_here, index) else stringResource(R.string.sources_desktop, index)
    val scale by animateFloatAsState(if (live && !context.picking) LIVE_DESKTOP_SCALE else 1f, label = "liveDesktop")
    Column(
        Modifier.width(width).graphicsLayer {
            scaleX = scale
            scaleY = scale
        }.pressable({ context.onSwitch(display, index) }).semantics {
            selected = live
            contentDescription = title
        },
    ) {
        Box(
            Modifier
                .size(width, height)
                .clip(peeringShapes.extraSmall)
                .background(PeeringColors.surface)
                .border(
                    when {
                        live -> BorderStroke(2.dp, PeeringColors.accent)
                        current -> BorderStroke(1.5.dp, PeeringColors.ink.copy(alpha = 0.5f))
                        else -> BorderStroke(1.dp, PeeringColors.ink.copy(alpha = 0.18f))
                    },
                    peeringShapes.extraSmall,
                ),
            contentAlignment = Alignment.Center,
        ) {
            val bitmap = picture
            if (bitmap != null) {
                Image(bitmap = bitmap, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            } else {
                Icon(AppIcons.spaces, contentDescription = null, tint = PeeringColors.tertiary, modifier = Modifier.size(22.dp))
            }
            if (live && badge != null) PlaceBadge(badge, Modifier.align(Alignment.TopEnd).padding(4.dp))
        }
        Text(
            title,
            style = PeeringText.caption2.copy(fontSize = 10.sp, fontWeight = if (live) FontWeight.SemiBold else FontWeight.Normal),
            color = when {
                live -> PeeringColors.accent
                current -> PeeringColors.ink
                else -> PeeringColors.muted
            },
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        if (context.info.displays.size > 1) {
            Text(screen.title, style = PeeringText.caption2.copy(fontSize = 9.sp), color = PeeringColors.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** The desktop's own picture gives its shape; before one arrives the screen's, so the tile does not change shape. */
internal fun desktopShape(display: SpaceDisplay, index: Int, screen: CaptureSourceDescriptor): Float {
    val preview = display.preview(index)?.takeIf { it.shape != null }
    return if (preview != null) tileShape(preview.width.toDouble(), preview.height.toDouble())
    else tileShape(screen.pixelSize.width, screen.pixelSize.height)
}

private const val LIVE_DESKTOP_SCALE = 1.045f

/** Gives the pending mark up when the computer has not answered in time: a refused switch leaves the list as it was, so nothing in it would. */
@Composable
internal fun PendingDesktopTimeout(pending: PendingDesktop?, onExpired: () -> Unit) {
    LaunchedEffect(pending) {
        if (pending != null) {
            delay(PendingDesktop.TIMEOUT_MILLIS)
            onExpired()
        }
    }
}

/** The desktops change under the user, so while the panel shows them the computer is asked for fresh pictures. Window pictures are another request. */
@Composable
internal fun DesktopRefresh(showing: Boolean, presenter: SourcesPresenter) {
    LaunchedEffect(showing) {
        while (showing) {
            presenter.refreshDesktops()
            delay(DESKTOP_REFRESH_MILLIS)
        }
    }
}

private const val DESKTOP_REFRESH_MILLIS = 4_000L
