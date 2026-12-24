package pl.dmq.peering.feature.remote.search

import pl.dmq.peering.ui.theme.SearchCardShape
import android.content.Context
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.flowOf
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.RemoteUiState
import pl.dmq.peering.session.screen.search.SearchCatalog
import pl.dmq.peering.session.screen.search.SearchEntry
import pl.dmq.peering.session.screen.search.SearchRanking
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.blockTouches
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The search card over the live screen: a field and grouped results. */
@Composable
internal fun SearchCard(state: RemoteUiState, onPick: (SearchEntry) -> Unit, onClose: () -> Unit, modifier: Modifier = Modifier) {
    val port = LocalSessionSearch.current
    val context = LocalContext.current
    val store = remember(context) { context.getSharedPreferences("peering_search", Context.MODE_PRIVATE) }
    var query by remember { mutableStateOf("") }
    val places by remember(port) { port?.places ?: flowOf(SearchPlaces()) }.collectAsState(SearchPlaces())
    val search by remember(port) { port?.fileSearch ?: flowOf(null) }.collectAsState(null)
    LaunchedEffect(port) { port?.refreshPlaces() }
    // Typing is faster than the computer's index, so the ask waits for a pause.
    LaunchedEffect(query) {
        delay(FILE_SEARCH_PAUSE_MS)
        port?.searchFiles(query)
    }
    // Only the answer to what is in the field: an older one would list files that no longer match.
    val files = search?.takeIf { it.query == query }?.matches.orEmpty().map { SearchCatalog.file(it.path, it.isDirectory) }
    val labels = searchLabels(state.windowsHost)
    // Reading the installed apps out of the catalogue is not free, and the state ticks while the card is up.
    val known = remember(state.catalog, places, state.windowsHost) { SearchCatalog.entries(searchInput(state, places), labels) }
    val entries = known + files
    val recents = store.getString(RECENTS_KEY, "").orEmpty().split('\n')
    val sections = SearchRanking.sections(entries.map { it.item }, query, recents)
    val byId = entries.associateBy { it.item.id }
    val pick = { entry: SearchEntry ->
        store.edit().putString(RECENTS_KEY, SearchRanking.recording(entry.item.id, recents).joinToString("\n")).apply()
        onPick(entry)
    }
    val note = searchNote(query, sections.isEmpty(), port?.canSearchFiles != true && !state.windowsHost)
    Column(modifier.widthIn(max = 520.dp).fillMaxWidth().sessionSurface(SearchCardShape).blockTouches()) {
        SearchInputRow(
            query,
            onChange = { query = it },
            onGo = { sections.firstOrNull()?.items?.firstOrNull()?.let { byId[it.id] }?.let(pick) },
            onClose = onClose,
        )
        SearchResults(sections, byId, note, pick, Modifier.weight(1f, fill = false))
    }
}

@Composable
private fun searchNote(query: String, empty: Boolean, hostCannotSearch: Boolean): String? = when {
    query.isEmpty() -> null
    hostCannotSearch -> stringResource(R.string.search_update_host)
    empty -> stringResource(R.string.search_no_results)
    else -> null
}

@Composable
private fun SearchInputRow(query: String, onChange: (String) -> Unit, onGo: () -> Unit, onClose: () -> Unit) {
    val focus = remember { FocusRequester() }
    // Focused once the card is drawn: bringing up the keyboard would hold back the first frame.
    LaunchedEffect(Unit) {
        delay(FOCUS_DELAY_MS)
        focus.requestFocus()
    }
    Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = 10.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(SessionIcons.search, contentDescription = null, tint = PeeringColors.muted, modifier = Modifier.size(22.dp))
        Box(Modifier.weight(1f).padding(start = 10.dp)) {
            if (query.isEmpty()) Text(stringResource(R.string.search_field), style = PeeringText.title3, color = PeeringColors.tertiary, maxLines = 1)
            BasicTextField(
                value = query,
                onValueChange = onChange,
                singleLine = true,
                textStyle = PeeringText.title3.copy(color = PeeringColors.ink),
                cursorBrush = SolidColor(PeeringColors.accent),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false, imeAction = ImeAction.Go),
                keyboardActions = KeyboardActions(onGo = { onGo() }),
                modifier = Modifier.fillMaxWidth().focusRequester(focus),
            )
        }
        val label = stringResource(if (query.isEmpty()) R.string.search_close else R.string.search_clear_query)
        Box(
            Modifier.width(44.dp).height(32.dp).tappable({ if (query.isEmpty()) onClose() else onChange("") }),
            contentAlignment = Alignment.Center,
        ) {
            Icon(SessionIcons.clearSearch, contentDescription = label, tint = PeeringColors.muted, modifier = Modifier.size(22.dp))
        }
    }
}

private const val RECENTS_KEY = "spotlightRecents"
private const val FILE_SEARCH_PAUSE_MS = 250L
private const val FOCUS_DELAY_MS = 200L
