package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.JustifiedRows
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.CaptureSourceDescriptor
import pl.dmq.peering.wire.SpaceDisplay

/** A desktop of a screen, or the screen whole where there are no desktops to show. */
internal sealed interface ScreenTile {
    val screen: CaptureSourceDescriptor

    data class Whole(override val screen: CaptureSourceDescriptor) : ScreenTile

    data class Desktop(override val screen: CaptureSourceDescriptor, val display: SpaceDisplay, val index: Int) : ScreenTile
}

/** Desktops have no names to match, so a search shows screens whole. */
internal fun screenTiles(screens: List<CaptureSourceDescriptor>, desktops: DesktopContext?): List<ScreenTile> = screens.flatMap { screen ->
    val display = (screen.source as? CaptureSource.Display)?.let { desktops?.info?.display(it.id) }?.takeIf { it.count > 0 }
    if (display == null) listOf(ScreenTile.Whole(screen)) else (1..display.count).map { ScreenTile.Desktop(screen, display, it) }
}

/** Every desktop of every screen in one grid: a row per screen would leave most of each row empty. */
internal fun LazyListScope.screenRows(
    screens: List<CaptureSourceDescriptor>,
    desktops: DesktopContext?,
    width: Dp,
    marking: Marking,
    presenter: SourcesPresenter,
    pick: (SourceTile) -> Unit,
) {
    if (screens.isEmpty()) return
    item(key = "screens-title") { ScreensHeading(screens, desktops, marking.picking) }
    val tiles = screenTiles(screens, desktops)
    val aspects = tiles.map { tile ->
        when (tile) {
            is ScreenTile.Whole -> tileShape(presenter.tile(tile.screen, false))
            is ScreenTile.Desktop -> desktopShape(tile.display, tile.index, tile.screen)
        }
    }
    packedRows("screens", tiles, aspects, width, listOf(TILE_HEIGHT.value)) { tile, height ->
        when (tile) {
            is ScreenTile.Whole -> {
                val shown = marking.tile(presenter, tile.screen)
                PreviewTile(shown, { pick(shown) }, badge = marking.place(tile.screen.source), height = height)
            }
            is ScreenTile.Desktop ->
                desktops?.let { DesktopTile(tile.display, tile.index, tile.screen, it, height, marking.place(tile.screen.source)) }
        }
    }
}

@Composable
private fun ScreensHeading(screens: List<CaptureSourceDescriptor>, desktops: DesktopContext?, picking: Boolean) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SectionTitle(stringResource(R.string.sources_section_screens))
        if (desktops == null) return@Column
        if (picking) Text(stringResource(R.string.sources_mosaic_desktop_note), style = PeeringText.caption2, color = PeeringColors.tertiary)
        screens.forEach { screen ->
            val display = (screen.source as? CaptureSource.Display)?.let { desktops.info.display(it.id) }
            if (display != null && needsScreenChip(screen.source == desktops.chosen, display)) ScreenChip(screen.title, showing = true)
        }
    }
}

/** Row heights taken in turn, so the windows sit loosely, some larger than their neighbours. */
private val CLOUD_HEIGHTS = listOf(112f, 144f, 96f, 128f)

/** Every window of every application in one flow, each at its own shape, with its application's icon by its name. */
internal fun LazyListScope.windowCloud(
    groups: List<ApplicationGroup>,
    width: Dp,
    marking: Marking,
    presenter: SourcesPresenter,
    features: SourcesFeatures,
    pick: (SourceTile) -> Unit,
) {
    val windows = groups.flatMap { group -> group.windows.map { it to (group.iconData ?: it.iconPNGData) } }
    val aspects = windows.map { (window, _) -> tileShape(presenter.tile(window, false)) }
    packedRows("windows", windows, aspects, width, CLOUD_HEIGHTS) { (window, icon), height ->
        val tile = marking.tile(presenter, window)
        val controls = if (marking.picking) {
            emptyList()
        } else {
            presenter.actionsFor(window, features).map { action -> TileControl(action) { presenter.perform(window, action) } }
        }
        PreviewTile(tile, { pick(tile) }, badge = marking.place(window.source), controls = controls, height = height, appIcon = icon)
    }
}

/** Lazy by row, so only what is on screen is composed. */
private fun <T> LazyListScope.packedRows(
    key: String,
    values: List<T>,
    aspects: List<Float>,
    width: Dp,
    targets: List<Float>,
    cell: @Composable (T, Dp) -> Unit,
) {
    val rows = JustifiedRows.pack(aspects, width.value, targets, TILE_GAP.value)
    items(rows, key = { "$key-${it.indices.first}" }) { row ->
        Row(Modifier.padding(bottom = 2.dp), horizontalArrangement = Arrangement.spacedBy(TILE_GAP)) {
            row.indices.forEach { cell(values[it], row.height.dp) }
        }
    }
}
