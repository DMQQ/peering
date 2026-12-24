package pl.dmq.peering.session.screen.search

import pl.dmq.peering.wire.CaptureSourceDescriptor
import pl.dmq.peering.wire.SpaceDisplay

data class SearchApp(val bundleIdentifier: String, val title: String, val iconData: String? = null)

data class SearchChat(val id: String, val title: String, val directory: String)

/** Everything that can be found without asking the computer. [terminals] are id to name. */
data class SearchInput(
    val running: List<CaptureSourceDescriptor> = emptyList(),
    val installed: List<SearchApp> = emptyList(),
    val windows: List<CaptureSourceDescriptor> = emptyList(),
    val displays: List<CaptureSourceDescriptor> = emptyList(),
    val desktops: List<SpaceDisplay> = emptyList(),
    val chats: List<SearchChat> = emptyList(),
    val terminals: List<Pair<String, String>> = emptyList(),
    val windowsHost: Boolean = false,
)

/** The words of the entries, which only the app can put in the phone's language. */
class SearchLabels(
    val running: String,
    val desktop: (Int) -> String,
    val actionTitle: (String) -> String,
    /** The computer's own search: Spotlight on a Mac, the Start menu on Windows. */
    val systemSearch: String,
    val lock: String,
)
