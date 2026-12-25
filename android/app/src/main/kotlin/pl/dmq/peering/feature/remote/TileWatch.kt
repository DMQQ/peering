package pl.dmq.peering.feature.remote

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import kotlinx.coroutines.delay
import pl.dmq.peering.session.screen.TileOpenings
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.SetCaptureSource

/** What a tap on a mosaic tile does: opens it, and brings the arrangement back when no picture of it arrives. */
@Composable
internal fun rememberTileTap(model: RemoteModel, state: RemoteUiState): (CaptureSource) -> Unit {
    val openings = remember(model) { TileOpenings() }
    var opening by remember(model) { mutableStateOf<CaptureSource?>(null) }
    val latest by rememberUpdatedState(state)
    LaunchedEffect(opening) {
        val tile = opening ?: return@LaunchedEffect
        delay(TileOpenings.WAIT_MILLIS)
        opening = null
        // Something else chosen meanwhile is the person's own doing.
        if (latest.chosenSource != tile || !openings.gaveNothing(tile.stableId, latest.pictureIdentity?.sourceId)) return@LaunchedEffect
        latest.rememberedMosaic?.let { model.commands.send(SetCaptureSource(CaptureSource.Mosaic(it))) }
    }
    return { tile ->
        val tiles = latest.mosaic?.tiles.orEmpty().map { it.source.stableId }.toSet()
        if (openings.mayOpen(tiles, tile.stableId)) {
            opening = tile
            model.commands.send(SetCaptureSource(tile))
        }
    }
}
