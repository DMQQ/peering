package pl.dmq.peering.feature.remote.search

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.search.SearchEntry
import pl.dmq.peering.session.screen.search.SearchKind
import pl.dmq.peering.session.screen.search.SearchSection
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The grouped rows, as tall as they are up to [TALLEST], with a line under them when there is something to say. */
@Composable
internal fun SearchResults(
    sections: List<SearchSection>,
    entries: Map<String, SearchEntry>,
    note: String?,
    onPick: (SearchEntry) -> Unit,
    modifier: Modifier = Modifier,
) {
    val scroll = rememberScrollState()
    val slide = remember { SearchSlidePick() }
    val haptics = LocalHapticFeedback.current
    val shown = sections.flatMapTo(HashSet()) { section -> section.items.map { it.id } }
    val slides = slide.list(
        shown,
        enabled = { scroll.maxValue == 0 },
        onSlide = { haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove) },
        onPick = { id -> entries[id]?.let(onPick) },
    )
    Column(
        modifier.heightIn(max = TALLEST).then(slides).verticalScroll(scroll).padding(bottom = 8.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        for (section in sections) {
            Text(
                title(section.kind),
                style = PeeringText.captionSemibold,
                color = PeeringColors.muted,
                modifier = Modifier.padding(start = 24.dp, end = 24.dp, top = 10.dp),
            )
            for (item in section.items) {
                val entry = entries[item.id] ?: continue
                SearchRow(entry, slide.lit == entry.item.id, { onPick(entry) }, slide.row(entry.item.id).padding(horizontal = 10.dp))
            }
        }
        if (note != null) {
            Text(note, style = PeeringText.footnote, color = PeeringColors.muted, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
        }
    }
}

@Composable
private fun title(kind: SearchKind?): String = when (kind) {
    null -> stringResource(R.string.search_recent)
    SearchKind.APPS -> stringResource(R.string.search_apps)
    SearchKind.WINDOWS -> stringResource(R.string.search_windows)
    SearchKind.PEERING -> "Peering"
    SearchKind.ACTIONS -> stringResource(R.string.search_actions)
    SearchKind.FILES -> stringResource(R.string.search_files)
}

private val TALLEST = 420.dp
