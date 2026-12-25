package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.util.Locale
import kotlin.math.roundToInt
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.ControlsDivider
import pl.dmq.peering.ui.kit.ScreenScaleSlider
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.ControlTileShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The open pill: who is connected, four readings, the screen size, the session's controls and the hold to disconnect. */
@Composable
internal fun StatusCard(ui: StatusUi, actions: StatusActions, onClose: () -> Unit) {
    Column(
        Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).tappable(onClose).padding(start = 16.dp, end = 20.dp, top = 14.dp, bottom = 14.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Header(ui)
        Readings(ui)
        ControlsDivider()
        if (ui.host.offersScreenSize) {
            ScreenScaleSlider(
                steps = ui.host.screenScaleSteps,
                current = ui.host.computerScreenScale,
                label = stringResource(R.string.session_screen_size),
                onCommit = actions.onScreenScale,
                onHoldingChange = actions.onHoldingScreenScale,
            )
        }
        ControlsDivider()
        TileGrid(tiles(ui, actions))
        ControlsDivider()
        HoldToDisconnect(actions.onDisconnect)
    }
}

@Composable
private fun Header(ui: StatusUi) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        ComputerAvatar(ui.wallpaper, ui.overlay, size = 40.dp)
        Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
            val name = ui.overlay.hostName ?: stringResource(R.string.remote_computer_fallback)
            Text(name, style = PeeringText.subheadlineSemibold, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            ui.sourceTitle?.let { Text(it, style = PeeringText.caption, color = PeeringColors.muted, maxLines = 1, overflow = TextOverflow.Ellipsis) }
        }
    }
}

@Composable
private fun Readings(ui: StatusUi) {
    val kilobits = ui.rate.kilobitsPerSecond.coerceAtLeast(0.0)
    val unit = if (kilobits >= KILOBITS_PER_MEGABIT) "Mbps" else "kbps"
    val bitrate = if (kilobits >= KILOBITS_PER_MEGABIT) String.format(Locale.getDefault(), "%.1f", kilobits / KILOBITS_PER_MEGABIT) else "${kilobits.roundToInt()}"
    val path = ui.overlay.path?.let { pathTitle(it, ui.overlay.movedPath) } ?: stringResource(R.string.session_none)
    val frames = ui.rate.framesPerSecond.coerceAtLeast(0.0).roundToInt()
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Reading(path, AppIcons.network, stringResource(R.string.session_connection), Modifier.weight(1f))
        Reading(ui.overlay.latencyMs?.let { "$it ms" } ?: "-", SessionIcons.speed, stringResource(R.string.session_ping), Modifier.weight(1f))
        Reading("$frames fps", AppIcons.display, "fps", Modifier.weight(1f))
        Reading("$bitrate $unit", AppIcons.download, unit, Modifier.weight(1f))
    }
}

/** A reading, not a button, so it has no surface that would suggest a press. */
@Composable
private fun Reading(value: String, icon: ImageVector, caption: String, modifier: Modifier = Modifier) {
    TileContent(value, icon, Color.White.copy(alpha = 0.85f), modifier.heightIn(min = 56.dp).clearAndSetSemantics { contentDescription = "$caption, $value" })
}

@Composable
private fun TileContent(title: String, icon: ImageVector, tint: Color, modifier: Modifier = Modifier) {
    Column(modifier.padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(5.dp, Alignment.CenterVertically), horizontalAlignment = Alignment.CenterHorizontally) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(20.dp))
        Text(title, style = PeeringText.caption.copy(fontSize = 12.sp, fontWeight = FontWeight.Medium), color = tint, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

private class Tile(val title: String, val icon: ImageVector, val onClick: () -> Unit, val tint: Color = PeeringColors.ink)

@Composable
private fun tiles(ui: StatusUi, actions: StatusActions): List<Tile> = listOfNotNull(
    Tile(stringResource(if (ui.soundOn) R.string.session_mute else R.string.session_unmute), SessionIcons.sound, actions.onToggleSound),
    Tile(stringResource(R.string.remote_chip_screenshot), AppIcons.camera, actions.onScreenshot),
    ui.zoomPercent?.let { Tile("$it%", AppIcons.refresh, actions.onResetZoom) },
    Tile(stringResource(R.string.remote_chip_immersive), SessionIcons.immersive, actions.onImmersive),
    Tile(stringResource(R.string.remote_chip_lock), AppIcons.encrypted, actions.onLock).takeIf { ui.screenControls },
    Tile(
        stringResource(if (ui.darkened) R.string.remote_chip_restore else R.string.remote_chip_darken),
        if (ui.darkened) SessionIcons.bright else SessionIcons.dim,
        actions.onToggleDark,
    ).takeIf { ui.screenControls },
    Tile(stringResource(R.string.remote_chip_connect), AppIcons.devices, actions.onStepAway),
    Tile(
        stringResource(R.string.remote_chip_terminal),
        SessionIcons.terminal,
        actions.onOpenTerminal,
        if (ui.terminalAttention) PeeringColors.caution else PeeringColors.ink,
    ).takeIf { ui.terminalOffered },
    Tile(stringResource(R.string.session_mode), AppIcons.grid, actions.onChangeMode),
    Tile(stringResource(R.string.session_mosaic), AppIcons.grid, actions.onBackToMosaic, PeeringColors.accent).takeIf { ui.canReturnToMosaic },
)

@Composable
private fun TileGrid(tiles: List<Tile>) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        tiles.chunked(COLUMNS).forEach { row ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                row.forEach { tile ->
                    TileContent(
                        tile.title,
                        tile.icon,
                        tile.tint,
                        Modifier.weight(1f).height(56.dp).clip(ControlTileShape).background(PeeringColors.surface).tappable(tile.onClick),
                    )
                }
                repeat(COLUMNS - row.size) { Box(Modifier.weight(1f)) }
            }
        }
    }
}

private const val COLUMNS = 4
private const val KILOBITS_PER_MEGABIT = 1000.0
