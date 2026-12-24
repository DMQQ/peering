package pl.dmq.peering.feature.remote

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.pressFeedback
import pl.dmq.peering.ui.kit.rememberDecodedBitmap
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes
import pl.dmq.peering.wire.CaptureSourceKind
import pl.dmq.peering.wire.fromBase64

/** A shape bound: an extreme window would otherwise draw as a sliver. */
private const val MIN_SHAPE = 0.4f
private const val MAX_SHAPE = 2.5f
private const val DEFAULT_SHAPE = 1.6f

/** The height a picture tile is drawn at outside a packed row; its width follows the shape of what it shows. */
val TILE_HEIGHT: Dp = 97.5.dp

val TILE_GAP: Dp = 8.dp

/** The tile that is the picture steps forward by a quarter of the gap either side. */
private const val LIVE_SCALE = 1.045f

/** The shape a source is drawn at, held within bounds so that no tile is a sliver. */
internal fun tileShape(width: Double, height: Double): Float =
    if (width > 0 && height > 0) (width / height).toFloat().coerceIn(MIN_SHAPE, MAX_SHAPE) else DEFAULT_SHAPE

internal fun tileShape(tile: SourceTile): Float {
    val thumbnail = tile.thumbnail ?: return tileShape(tile.pixelSize.width, tile.pixelSize.height)
    return tileShape(thumbnail.width.toDouble(), thumbnail.height.toDouble())
}

/** A picture of a screen or window with its name and owner under it, outlined in the blue while it is the one on screen. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun PreviewTile(
    tile: SourceTile,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    badge: Int? = null,
    controls: List<TileControl> = emptyList(),
    dimmed: Boolean = false,
    height: Dp = TILE_HEIGHT,
    appIcon: String? = null,
) {
    val live = tile.selected && badge == null
    var controlsShown by remember { mutableStateOf(false) }
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    val width = height * tileShape(tile)
    val scale by animateFloatAsState(if (live) LIVE_SCALE else 1f, label = "liveTile")
    Column(
        modifier
            .width(width)
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
            }
            .alpha(if (dimmed) 0.5f else 1f)
            .pressFeedback(interaction)
            .combinedClickable(
                interactionSource = interaction,
                indication = null,
                enabled = !dimmed,
                role = Role.Button,
                onLongClick = controls.takeIf { it.isNotEmpty() }?.let {
                    {
                        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        controlsShown = true
                    }
                },
                onClick = {
                    controlsShown = false
                    onClick()
                },
            )
            .semantics {
                selected = tile.selected
                contentDescription = listOfNotNull(tile.title, tile.subtitle).joinToString(", ")
            },
    ) {
        Box(
            Modifier
                .size(width, height)
                .clip(peeringShapes.extraSmall)
                .background(PeeringColors.surface)
                .border(
                    if (tile.selected) BorderStroke(2.dp, PeeringColors.accent) else BorderStroke(1.dp, PeeringColors.ink.copy(alpha = 0.18f)),
                    peeringShapes.extraSmall,
                ),
            contentAlignment = Alignment.Center,
        ) {
            TilePicture(tile)
            badge?.let { PlaceBadge(it, Modifier.align(Alignment.TopEnd).padding(4.dp)) }
            if (controlsShown) {
                TileControlBar(controls, onDone = { controlsShown = false }, Modifier.align(Alignment.BottomCenter).padding(6.dp), stacked = width < controlRowWidth(controls.size))
            }
        }
        TileCaption(tile, live, appIcon)
    }
}

@Composable
private fun TileCaption(tile: SourceTile, live: Boolean, appIcon: String?) {
    Row(
        Modifier.padding(top = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        appIcon?.let { ApplicationIcon(it, 26.dp, AppIcons.window) }
        Column {
            Text(
                tile.title,
                style = PeeringText.caption.copy(fontWeight = if (live) FontWeight.SemiBold else FontWeight.Medium),
                color = if (live) PeeringColors.accent else PeeringColors.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            tile.subtitle?.let {
                Text(it, style = PeeringText.caption2.copy(fontSize = 10.sp), color = PeeringColors.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

/** The place a picked tile will take in a mosaic. */
@Composable
internal fun PlaceBadge(place: Int, modifier: Modifier = Modifier) {
    Box(modifier.size(18.dp).background(PeeringColors.accent, CircleShape), contentAlignment = Alignment.Center) {
        Text(place.toString(), style = PeeringText.caption2.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold), color = PeeringColors.ink)
    }
}

@Composable
private fun TilePicture(tile: SourceTile) {
    val thumbnail = tile.thumbnail
    val key = thumbnail?.let { "thumb:${tile.source.stableId}:${it.jpegData.contentHashCode()}" }
    val picture by rememberDecodedBitmap(key) { thumbnail?.jpegData }
    val bitmap = picture
    if (bitmap != null) {
        Image(bitmap = bitmap, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
    } else {
        Icon(tile.kind.placeholder(), contentDescription = null, tint = PeeringColors.tertiary, modifier = Modifier.size(28.dp))
    }
}

/** An application's mark at [size], or a plain glyph while the computer has sent none. */
@Composable
internal fun ApplicationIcon(data: String?, size: Dp, fallback: ImageVector = AppIcons.grid) {
    val icon by rememberDecodedBitmap(data?.let { "icon:${it.hashCode()}" }) { data?.fromBase64() }
    val bitmap = icon
    if (bitmap != null) {
        Image(bitmap = bitmap, contentDescription = null, modifier = Modifier.size(size).clip(peeringShapes.extraSmall))
    } else {
        Icon(fallback, contentDescription = null, tint = PeeringColors.muted, modifier = Modifier.size(size))
    }
}

/** Dashed and empty: a place a tile could be. Tapping it makes one. */
@Composable
internal fun AddTile(label: String, onClick: () -> Unit, modifier: Modifier = Modifier, busy: Boolean = false, enabled: Boolean = true) {
    val line = PeeringColors.ink.copy(alpha = 0.18f)
    Box(
        modifier
            .size(TILE_HEIGHT * 0.75f, TILE_HEIGHT)
            .clip(peeringShapes.extraSmall)
            .alpha(if (enabled) 1f else 0.4f)
            .tappable(onClick, enabled = enabled && !busy)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.fillMaxSize()) {
            drawRoundRect(
                color = line,
                cornerRadius = CornerRadius(12.dp.toPx()),
                style = Stroke(width = 1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx()))),
            )
        }
        if (busy) {
            PeeringSpinner(size = 20.dp, color = PeeringColors.muted)
        } else {
            Icon(SessionIcons.add, contentDescription = null, tint = PeeringColors.muted, modifier = Modifier.size(22.dp))
        }
    }
}

private fun CaptureSourceKind.placeholder(): ImageVector = when (this) {
    CaptureSourceKind.DISPLAY -> AppIcons.display
    CaptureSourceKind.APPLICATION -> AppIcons.grid
    CaptureSourceKind.WINDOW -> AppIcons.window
}
