package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.dock.PruneWhenDue
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes

/** What the computer has installed and is not running, as many to a row as fit. [shownApplication] is the app whose picture is up, which ends an app's wait. */
internal fun LazyListScope.installedGrid(
    installed: List<InstalledApplication>,
    presenter: SourcesPresenter,
    shownApplication: String?,
    grid: IconGrid,
    onPicked: () -> Unit,
) {
    if (installed.isEmpty()) return
    item(key = "installed-title") { SectionTitle(stringResource(R.string.sources_installed)) }
    items(installed.chunked(grid.columns), key = { row -> "installed-${row.first().title}" }) { row ->
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(IconGrid.GAP)) {
            row.forEach { application -> InstalledCell(application, presenter, shownApplication, grid.iconSize, onPicked, Modifier.weight(1f)) }
            repeat(grid.columns - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
    item(key = "installed-note") { Text(stringResource(R.string.sources_installed_note), style = PeeringText.caption2, color = PeeringColors.tertiary) }
}

/**
 * One app to open. The panel stays up with a spinner on the icon until the app is in view, so a slow computer reads as
 * working and not as a tap that was missed, and a second tap meanwhile does nothing.
 */
@Composable
private fun InstalledCell(
    application: InstalledApplication,
    presenter: SourcesPresenter,
    shownApplication: String?,
    iconSize: Dp,
    onPicked: () -> Unit,
    modifier: Modifier,
) {
    val pending = presenter.launches?.collectAsState()?.value
    PruneWhenDue(pending, presenter::pruneLaunches)
    val shown by rememberUpdatedState(shownApplication)
    var asked by remember { mutableStateOf(false) }
    LaunchedEffect(asked) {
        if (!asked) return@LaunchedEffect
        while (presenter.isLaunching(application.bundleIdentifier, shown)) delay(WAIT_STEP_MILLIS)
        onPicked()
    }
    val launching = presenter.isLaunching(application.bundleIdentifier, shownApplication)
    Column(
        modifier.tappable({
            presenter.launch(application, shownApplication)
            asked = true
        }, enabled = !launching),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Box(contentAlignment = Alignment.Center) {
            ApplicationIcon(application.iconData, iconSize)
            if (launching) {
                Box(Modifier.size(iconSize).clip(peeringShapes.extraSmall).background(PeeringColors.onInk.copy(alpha = 0.5f)), contentAlignment = Alignment.Center) { PeeringSpinner(size = 22.dp) }
            }
        }
        Text(application.title, style = PeeringText.caption2.copy(fontSize = 10.sp), color = PeeringColors.ink, maxLines = 2, textAlign = TextAlign.Center)
    }
}

/** The installed apps' cells: six across on most phones, five on a narrow one, more on a tablet. */
internal class IconGrid(val columns: Int, val iconSize: Dp) {
    companion object {
        val GAP = 6.dp
        private val NARROWEST_CELL = 52.dp

        fun fitting(width: Dp): IconGrid {
            val columns = ((width + GAP) / (NARROWEST_CELL + GAP)).toInt().coerceAtLeast(1)
            val cell = (width - GAP * (columns - 1)) / columns
            return IconGrid(columns, minOf(cell - 6.dp, LARGEST_ICON))
        }

        private val LARGEST_ICON = 56.dp
    }
}

private const val WAIT_STEP_MILLIS = 100L
