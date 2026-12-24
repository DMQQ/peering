package pl.dmq.peering.feature.remote.search

import androidx.compose.runtime.compositionLocalOf
import kotlinx.coroutines.flow.Flow
import pl.dmq.peering.session.files.FileSearch
import pl.dmq.peering.session.screen.search.SearchChat

/** The chats and the terminals search can open; [terminals] are id to name. */
data class SearchPlaces(val chats: List<SearchChat> = emptyList(), val terminals: List<Pair<String, String>> = emptyList())

/** What search needs from the session beyond the screen's own state. */
interface SessionSearchPort {
    val places: Flow<SearchPlaces>

    /** Asks for the chats and terminals, which are otherwise asked for only by their own pages. */
    fun refreshPlaces()

    /** The computer's last answer about files, or null when it takes no file search. */
    val fileSearch: Flow<FileSearch?>

    val canSearchFiles: Boolean

    fun searchFiles(query: String)

    /** Has the hub come up on this chat the next time it opens. */
    fun openChat(id: String)

    fun openTerminal(id: String)

    /** Points the file browser at a found folder or file, ahead of the Files panel opening. */
    fun openFile(path: String, isDirectory: Boolean)
}

val LocalSessionSearch = compositionLocalOf<SessionSearchPort?> { null }
