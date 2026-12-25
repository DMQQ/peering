package pl.dmq.peering.feature.agents.review

import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.AgentIcons
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringTextField
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** The search field and the filters button; a blue mark says a filter is on. */
@Composable
internal fun ReviewSearchBar(search: String, onSearch: (String) -> Unit, filtered: Boolean, onFilters: () -> Unit, modifier: Modifier = Modifier) {
    Row(modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        PeeringTextField(
            search,
            onSearch,
            label = stringResource(R.string.rv_search),
            modifier = Modifier.weight(1f),
            trailingIcon = if (search.isEmpty()) {
                null
            } else {
                {
                    IconButton(onClick = { onSearch("") }) {
                        Icon(AppIcons.close, contentDescription = stringResource(R.string.rv_clear_search), tint = PeeringColors.muted)
                    }
                }
            },
        )
        IconButton(onClick = onFilters) {
            Icon(AgentIcons.filter, contentDescription = stringResource(R.string.rv_filters), tint = if (filtered) PeeringColors.accent else PeeringColors.ink)
        }
    }
}

/** What replaces the search field while files are selected: the count, and the two things to do with them. */
@Composable
internal fun ReviewActionBar(count: Int, onClear: () -> Unit, onReject: () -> Unit, onReviewed: () -> Unit) {
    BoxWithConstraints(Modifier.fillMaxWidth()) {
    val measurer = rememberTextMeasurer()
    val long = stringResource(R.string.rv_send_back)
    val words = listOf(stringResource(R.string.rv_selected, count), long, stringResource(R.string.rv_reviewed))
    val needed = with(LocalDensity.current) { words.sumOf { measurer.measure(it, PeeringText.footnoteMedium).size.width }.toDp() } + ACTION_BAR_CHROME
    val rejectTitle = if (needed <= maxWidth) long else stringResource(R.string.rv_reject)
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        IconButton(onClick = onClear) {
            Icon(AppIcons.close, contentDescription = stringResource(R.string.rv_clear_selection), tint = PeeringColors.ink)
        }
        Text(stringResource(R.string.rv_selected, count), style = PeeringText.footnoteMedium, color = PeeringColors.ink.copy(alpha = 0.75f), modifier = Modifier.weight(1f))
        TextButton(onClick = onReject) { Text(rejectTitle, color = PeeringColors.danger, maxLines = 1) }
        Row(
            Modifier.height(48.dp).clip(PillShape).background(PeeringColors.accent).tappable(onReviewed).padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Icon(AppIcons.check, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(16.dp))
            Text(stringResource(R.string.rv_reviewed), style = PeeringText.footnoteMedium, color = PeeringColors.ink, maxLines = 1)
        }
    }
    }
}

/** Everything in the action bar that is not words: margins, gaps, the clear button and the buttons' padding. */
private val ACTION_BAR_CHROME = 180.dp

/** How many changed files the filter leaves out; opens the filters. */
@Composable
internal fun HiddenByFiltersRow(count: Int, onOpen: () -> Unit) {
    Text(
        stringResource(R.string.rv_hidden_count, count),
        style = PeeringText.footnoteMedium,
        color = PeeringColors.muted,
        modifier = Modifier.fillMaxWidth().tappable(onOpen).padding(vertical = 10.dp),
    )
}
