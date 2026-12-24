package pl.dmq.peering.feature.remote.search

import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.LiveRegionMode
import android.os.SystemClock
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.search.SearchEntry
import pl.dmq.peering.session.screen.search.SearchOpening
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** What was picked in search and is still on its way onto the screen. */
internal class Opening(val entry: SearchEntry, val waitsFor: SearchOpening)

/** The capsule that says so until it is there. */
@Composable
internal fun OpeningNote(opening: Opening, shownSourceId: String?, isLaunching: (String) -> Boolean, onDone: () -> Unit) {
    val shown by rememberUpdatedState(shownSourceId)
    val launching by rememberUpdatedState(isLaunching)
    LaunchedEffect(opening) {
        val began = SystemClock.elapsedRealtime()
        do {
            delay(CHECK_MS)
            val pending = (opening.waitsFor as? SearchOpening.Application)?.let { launching(it.bundleIdentifier) } == true
        } while (!opening.waitsFor.isOver(shown, pending, SystemClock.elapsedRealtime() - began))
        onDone()
    }
    Row(
        Modifier.height(44.dp).sessionSurface(PillShape).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }.padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        SearchIcon(opening.entry, size = 24, tiled = false)
        Text(
            stringResource(R.string.search_opening, opening.entry.item.title),
            style = PeeringText.subheadlineMedium,
            color = PeeringColors.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false),
        )
        PeeringSpinner(size = 18.dp)
    }
}

private const val CHECK_MS = 100L
