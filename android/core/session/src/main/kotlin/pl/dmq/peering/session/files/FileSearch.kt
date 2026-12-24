package pl.dmq.peering.session.files

import pl.dmq.peering.wire.RemoteFileMatch

/** A search of the computer's files by name. [matches] is null until the answer to [query] arrives. */
data class FileSearch(val query: String, val matches: List<RemoteFileMatch>? = null)
