package pl.dmq.peering.feature.remote.search

import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.RemoteUiState
import pl.dmq.peering.feature.remote.SourceGrouping
import pl.dmq.peering.session.screen.search.SearchApp
import pl.dmq.peering.session.screen.search.SearchGeneralAction
import pl.dmq.peering.session.screen.search.SearchInput
import pl.dmq.peering.session.screen.search.SearchLabels
import pl.dmq.peering.wire.spaces

internal fun searchInput(state: RemoteUiState, places: SearchPlaces): SearchInput {
    val catalog = state.catalog
    return SearchInput(
        running = catalog?.applications.orEmpty(),
        installed = catalog?.let(SourceGrouping::installedApplications).orEmpty()
            .map { SearchApp(it.bundleIdentifier, it.title, it.iconData) },
        windows = catalog?.windows.orEmpty(),
        displays = catalog?.displays.orEmpty(),
        desktops = catalog?.spaces?.displays.orEmpty(),
        chats = places.chats,
        terminals = places.terminals,
        windowsHost = state.windowsHost,
    )
}

@Composable
internal fun searchLabels(windowsHost: Boolean): SearchLabels {
    val titles = SearchGeneralAction.entries.associate { it.id to stringResource(it.titleRes()) }
    val context = LocalContext.current
    return SearchLabels(
        running = stringResource(R.string.search_running),
        desktop = { context.getString(R.string.search_desktop, it) },
        actionTitle = { titles.getValue(it) },
        systemSearch = stringResource(if (windowsHost) R.string.search_start else R.string.search_mac_spotlight),
        lock = stringResource(R.string.search_lock),
    )
}

private fun SearchGeneralAction.titleRes(): Int = when (this) {
    SearchGeneralAction.COPY -> R.string.search_action_copy
    SearchGeneralAction.PASTE -> R.string.search_action_paste
    SearchGeneralAction.CUT -> R.string.search_action_cut
    SearchGeneralAction.UNDO -> R.string.search_action_undo
    SearchGeneralAction.REDO -> R.string.search_action_redo
    SearchGeneralAction.SELECT_ALL -> R.string.search_action_select_all
    SearchGeneralAction.SAVE -> R.string.search_action_save
    SearchGeneralAction.FIND -> R.string.search_action_find
    SearchGeneralAction.NEW_TAB -> R.string.search_action_new_tab
    SearchGeneralAction.REOPEN_TAB -> R.string.search_action_reopen_tab
    SearchGeneralAction.CLOSE -> R.string.search_action_close
    SearchGeneralAction.NEW_WINDOW -> R.string.search_action_new_window
    SearchGeneralAction.RELOAD -> R.string.search_action_reload
    SearchGeneralAction.QUIT -> R.string.search_action_quit
    SearchGeneralAction.SPOTLIGHT -> R.string.search_action_spotlight
    SearchGeneralAction.MISSION_CONTROL -> R.string.search_action_mission_control
    SearchGeneralAction.SCREENSHOT -> R.string.search_action_screenshot
}
