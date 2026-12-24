package pl.dmq.peering.session.screen.search

/** In the order the groups are shown. */
enum class SearchKind { APPS, WINDOWS, PEERING, ACTIONS, FILES }

/** One thing the search card can find. */
data class SearchItem(val id: String, val kind: SearchKind, val title: String, val subtitle: String? = null)

/** A group of results; [kind] is null for the recent picks shown before anything is typed. */
data class SearchSection(val kind: SearchKind?, val items: List<SearchItem>)
