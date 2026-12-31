package pl.dmq.peering.feature.connect

import android.os.Build
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.stage.LocalCardLift
import pl.dmq.peering.session.hosts.ComputerFrame
import pl.dmq.peering.ui.kit.computer.ComputerLayout
import pl.dmq.peering.ui.kit.computer.computerFrameOf
import pl.dmq.peering.ui.kit.MacThumbnail
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.greyscale
import pl.dmq.peering.ui.kit.rememberMacWallpaper
import pl.dmq.peering.ui.theme.MacCardShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** What a card's dot and backdrop say about its computer. */
internal enum class MacPresence { Connected, Online, Offline }

/** A computer to connect to: its name, and the computer itself wearing its own wallpaper (MacCard.swift). */
@Composable
internal fun MacCard(
    hostId: String,
    name: String,
    detail: String,
    presence: MacPresence,
    modifier: Modifier = Modifier,
    tag: String? = null,
    footerHeight: Dp = 0.dp,
    showsMac: Boolean = true,
    isLookedFor: Boolean = false,
) {
    val lift = LocalCardLift.current.takeIf { showsMac }
    val bounds = remember(hostId) { CardBounds() }
    fun note() {
        val card = bounds.card ?: return
        lift?.note(hostId, card, bounds.screen ?: return)
    }
    Box(modifier.fillMaxWidth().onGloballyPositioned { bounds.card = it.boundsInWindow(); note() }.clip(MacCardShape).background(PeeringColors.surface)) {
        CardBackdrop(hostId, presence == MacPresence.Offline, Modifier.matchParentSize())
        Column(
            Modifier.fillMaxWidth().padding(16.dp).padding(bottom = footerHeight),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            val density = LocalDensity.current
            val frame = computerFrameOf(hostId)
            val screen = Modifier.padding(top = 8.dp).onGloballyPositioned { placed ->
                bounds.screen = with(density) { screenOf(placed.boundsInWindow(), THUMBNAIL_WIDTH.toPx(), frame) }
                note()
            }
            MacThumbnail(hostId, presence == MacPresence.Offline, THUMBNAIL_WIDTH, screen.alpha(if (showsMac) 1f else 0f))
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    MacName(name)
                    DetailLine(detail, presence, isLookedFor)
                }
                if (tag != null) {
                    Text(
                        tag,
                        style = PeeringText.caption2,
                        color = PeeringColors.ink,
                        modifier = Modifier.clip(PillShape).background(PeeringColors.onInk.copy(alpha = 0.5f)).padding(horizontal = 8.dp, vertical = 3.dp),
                    )
                }
            }
        }
    }
}

/** Where one card and its little screen were last laid out. */
private class CardBounds {
    var card: Rect? = null
    var screen: Rect? = null
}

/** The screen inside a computer drawn across [drawn], centred. */
private fun screenOf(drawn: Rect, displayWidth: Float, frame: ComputerFrame): Rect {
    val layout = ComputerLayout.of(frame, displayWidth)
    return layout.focus.translate(drawn.center.x - layout.size.width / 2, drawn.top)
}

private val THUMBNAIL_WIDTH = 216.dp

/** Up to two lines, shrinking to 80 percent before the name is cut. */
@Composable
private fun MacName(name: String) {
    var scale by remember(name) { mutableFloatStateOf(1f) }
    Text(
        name,
        style = PeeringText.display(28f * scale),
        color = PeeringColors.ink,
        maxLines = 2,
        overflow = TextOverflow.Ellipsis,
        onTextLayout = { if (it.hasVisualOverflow && scale > 0.8f) scale = (scale - 0.05f).coerceAtLeast(0.8f) },
    )
}

@Composable
private fun DetailLine(detail: String, presence: MacPresence, isLookedFor: Boolean) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
        if (isLookedFor) {
            PeeringSpinner(size = 12.dp, color = PeeringColors.muted)
        } else if (presence != MacPresence.Offline) {
            val online = stringResource(R.string.mac_online)
            val tint = if (presence == MacPresence.Connected) PeeringColors.accent else PeeringColors.added
            Box(Modifier.size(10.dp).clip(CircleShape).background(tint).semantics { contentDescription = online })
        }
        Text(
            detail,
            style = PeeringText.footnoteMedium,
            color = if (presence == MacPresence.Connected) PeeringColors.accent else PeeringColors.ink.copy(alpha = 0.75f),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/** The wallpaper again, blurred and darkened behind the words; below Android 12 there is no blur, so only darkened. */
@Composable
private fun CardBackdrop(hostId: String, offline: Boolean, modifier: Modifier) {
    val wallpaper = rememberMacWallpaper(hostId) ?: return
    Box(modifier.alpha(0.6f)) {
        val blurred = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
        Image(
            wallpaper,
            null,
            Modifier.fillMaxSize().then(if (blurred) Modifier.blur(18.dp) else Modifier),
            contentScale = ContentScale.Crop,
            colorFilter = if (offline) greyscale() else null,
        )
        Box(Modifier.fillMaxSize().background(PeeringColors.onInk.copy(alpha = if (offline) 0.66f else 0.48f)))
    }
}
