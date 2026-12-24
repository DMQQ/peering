package pl.dmq.peering.session.controller

import pl.dmq.peering.session.connection.HostCapability

private const val SHORTEST_QUERY = 2

/** Asks the computer for files named like [query]. False when the query is too short or the computer cannot search. */
fun SessionController.searchFiles(query: String): Boolean {
    val live = link ?: return false
    val browser = files ?: return false
    if (query.length < SHORTEST_QUERY || !HostCapability.SearchesFiles.declaredBy(live.hello)) return false
    browser.search(query)
    return true
}
