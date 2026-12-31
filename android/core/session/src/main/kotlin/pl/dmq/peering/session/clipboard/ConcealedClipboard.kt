package pl.dmq.peering.session.clipboard

/**
 * Remembers the last secret that moved, in memory only. A secret pushed from the phone reaches the computer's clipboard
 * without its mark, and would be shown and kept when it is next pulled.
 */
internal class ConcealedClipboard {
    @Volatile
    private var secret: ClipboardContent? = null

    fun remember(content: ClipboardContent) {
        secret = content.concealed()
    }

    /** The content as the phone is to treat it. */
    fun received(content: ClipboardContent): ClipboardContent {
        if (content.isConcealed) remember(content)
        return if (holds(content)) content.concealed() else content
    }

    fun holds(content: ClipboardContent): Boolean {
        if (content is ClipboardContent.Text && content.text.isEmpty()) return false
        return secret?.holdsTheSameAs(content) == true
    }
}
