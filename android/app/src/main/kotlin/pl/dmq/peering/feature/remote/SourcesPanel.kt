package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.dock.shownApplicationOf
import pl.dmq.peering.session.screen.MosaicDesktopTap
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SearchField
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.wire.CaptureCatalog
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.CaptureSourceDescriptor
import pl.dmq.peering.wire.PixelSize
import pl.dmq.peering.wire.spaces

/**
 * The Apps panel: a search field, the mosaic and display banners, the virtual displays, every screen's desktops, every
 * window, then what is installed on the computer and not running. The computer is asked to keep the pictures fresh
 * while this is open.
 */
@Composable
fun SourcesPanel(
    catalog: CaptureCatalog?,
    chosen: CaptureSource?,
    presenter: SourcesPresenter,
    onPicked: () -> Unit,
    modifier: Modifier = Modifier,
    mosaic: MosaicPanel? = null,
    features: SourcesFeatures = SourcesFeatures(),
) {
    var query by rememberSaveable { mutableStateOf("") }
    var building by remember { mutableStateOf<MosaicPicks?>(null) }
    val spaces = catalog?.spaces?.takeIf { features.desktops && it.showsDesktops }
    val desktopPicks = rememberDesktopPicks(spaces, presenter, onPicked)
    val managed = catalog?.displays.orEmpty().filter { it.isManagedVirtualDisplay }
    val add = rememberVirtualDisplayAdd(managed.size, presenter)
    val metrics = LocalContext.current.resources.displayMetrics
    DesktopRefresh(spaces != null, presenter)
    DisposableEffect(presenter) {
        presenter.watchThumbnails(true)
        onDispose { presenter.watchThumbnails(false) }
    }
    val desktops = spaces?.takeIf { query.isBlank() }?.let { info ->
        DesktopContext(info, chosen, desktopPicks.pending, picking = building != null) { display, index ->
            val screen = catalog.displays.firstOrNull { it.source == CaptureSource.Display(display.displayId) }
            val picks = building
            if (picks == null) {
                desktopPicks.show(display, index)
                if (screen != null && chosen != screen.source) presenter.choose(presenter.tile(screen, true))
            } else if (screen != null) {
                val tap = MosaicDesktopTap.of(picks.place(screen.source) != null, desktopIsCurrent(display, index, desktopPicks.pending))
                if (tap.switches) desktopPicks.switch(display, index)
                if (tap.toggles) building = picks.toggled(screen.source)
            }
        }
    }
    val marking = Marking(chosen, building)
    val pick = { tile: SourceTile ->
        val picks = building
        if (picks != null) {
            building = picks.toggled(tile.source)
        } else {
            presenter.choose(tile)
            onPicked()
        }
    }
    Column(modifier.fillMaxWidth()) {
        SearchField(
            query,
            { query = it },
            stringResource(R.string.sources_search),
            Modifier.padding(start = CONTENT_PADDING, end = CONTENT_PADDING, top = 12.dp),
            filled = true,
            height = 46.dp,
        )
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val width = maxWidth - CONTENT_PADDING * 2
            LazyColumn(Modifier.fillMaxWidth(), contentPadding = PaddingValues(horizontal = CONTENT_PADDING, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (building == null) {
                    item(key = "banners") {
                        Banners(mosaic, add.takeIf { features.virtualDisplays && managed.isEmpty() }, presenter, onBuild = { building = it }, onPicked)
                    }
                }
                if (catalog == null || (catalog.displays + catalog.applications + catalog.windows).isEmpty()) {
                    item(key = "waiting") { Waiting() }
                    return@LazyColumn
                }
                if (building == null && features.virtualDisplays && managed.isNotEmpty()) {
                    item(key = "virtual") { VirtualDisplaysSection(managed, marking, features, add, presenter, pick) }
                }
                val screens = catalog.displays.filter { SourceGrouping.matches(it, query) && (building != null || !it.isVirtualDisplay) }
                screenRows(screens, desktops, width, marking, presenter, pick)
                val groups = SourceGrouping.filtered(SourceGrouping.applicationGroups(catalog.applications, catalog.windows), query)
                windowCloud(groups, width, marking, presenter, features, pick)
                if (building == null) {
                    installedGrid(SourceGrouping.installedNotRunning(catalog, query), presenter, shownApplicationOf(catalog, chosen), IconGrid.fitting(width), onPicked)
                }
            }
        }
        building?.let { picks ->
            MosaicPickerBar(
                picks,
                onBack = { building = null },
                onStart = {
                    val viewport = PixelSize(metrics.widthPixels.toDouble(), metrics.heightPixels.toDouble())
                    if (presenter.showMosaic(picks, viewport, catalog)) {
                        building = null
                        onPicked()
                    }
                },
            )
        }
    }
}

/** The inset of the list, wide enough that a tile which has stepped forward is not clipped. */
private val CONTENT_PADDING = 16.dp

@Composable
private fun Banners(
    mosaic: MosaicPanel?,
    add: VirtualDisplayAdd?,
    presenter: SourcesPresenter,
    onBuild: (MosaicPicks) -> Unit,
    onPicked: () -> Unit,
) {
    if (mosaic == null && add == null) return
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        when {
            mosaic == null -> Unit
            mosaic.arrangement == null -> MosaicBanner { onBuild(MosaicPicks()) }
            else -> Box(Modifier.weight(1f)) {
                MosaicEditRows(
                    mosaic,
                    onReturn = {
                        mosaic.remembered?.let(presenter::returnToMosaic)
                        onPicked()
                    },
                    onEdit = { onBuild(MosaicPicks(mosaic.sources)) },
                )
            }
        }
        add?.let { DisplayBanner(it) }
    }
}

@Composable
private fun Waiting() {
    Row(Modifier.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(AppIcons.display, contentDescription = null, tint = PeeringColors.muted)
        Text(stringResource(R.string.sources_waiting), style = PeeringText.subheadline, color = PeeringColors.muted)
    }
}

@Composable
internal fun SectionTitle(text: String) {
    Text(text.uppercase(), style = PeeringText.caption2.copy(fontSize = 10.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.1.sp), color = PeeringColors.muted)
}

/** What marks a tile: the source on screen, or while a mosaic is being picked, the sources picked so far. */
internal class Marking(private val chosen: CaptureSource?, private val picks: MosaicPicks?) {
    val picking: Boolean get() = picks != null

    fun place(source: CaptureSource?): Int? = source?.let { picks?.place(it) }

    fun tile(presenter: SourcesPresenter, descriptor: CaptureSourceDescriptor): SourceTile =
        presenter.tile(descriptor, if (picks != null) picks.place(descriptor.source) != null else descriptor.source == chosen)
}
