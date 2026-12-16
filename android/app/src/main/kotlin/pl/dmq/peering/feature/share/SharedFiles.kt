package pl.dmq.peering.feature.share

/** What another app handed over with a share: the documents to send to the computer, as content addresses. */
internal object SharedFiles {
    const val SEND = "android.intent.action.SEND"
    const val SEND_MULTIPLE = "android.intent.action.SEND_MULTIPLE"

    /** A share larger than this is cut, so a gallery's worth of picks cannot queue for hours behind one tap. */
    const val LIMIT = 100

    /**
     * The sendable addresses of a share. Only `content://` ones count: a `file://` address from another app could
     * name this app's own private files, and this app's own provider is refused for the same reason, since the app
     * itself can open what it serves while the sender could not.
     */
    fun parse(action: String?, single: String?, multiple: List<String>, clip: List<String>, ownAuthority: String): List<String> {
        val named = when (action) {
            SEND -> listOfNotNull(single).ifEmpty { clip.take(1) }
            SEND_MULTIPLE -> multiple.ifEmpty { clip }
            else -> return emptyList()
        }
        return named.filter { isSendable(it, ownAuthority) }.distinct().take(LIMIT)
    }

    private fun isSendable(address: String, ownAuthority: String): Boolean {
        if (!address.startsWith(CONTENT, ignoreCase = true)) return false
        val authority = address.substring(CONTENT.length).substringBefore('/').substringBefore('?').substringAfterLast('@')
        return authority.isNotEmpty() && !authority.equals(ownAuthority, ignoreCase = true)
    }

    private const val CONTENT = "content://"
}
