package pl.dmq.peering.feature.agents

private const val ELLIPSIS = "…"

/** Keeps both ends of a long name, where the folder or the file's type is. */
internal fun middleTruncated(text: String, limit: Int): String {
    if (text.length <= limit) return text
    val kept = limit - ELLIPSIS.length
    return text.take(kept / 2) + ELLIPSIS + text.takeLast(kept - kept / 2)
}
