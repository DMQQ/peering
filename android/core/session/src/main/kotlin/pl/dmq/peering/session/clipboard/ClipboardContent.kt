package pl.dmq.peering.session.clipboard

/** Something one clipboard holds: text, or a picture as PNG bytes. */
sealed interface ClipboardContent {
    /** Marked as secret by the app it was copied from: it may be pasted, never shown or kept. */
    val isConcealed: Boolean

    fun concealed(): ClipboardContent

    fun holdsTheSameAs(other: ClipboardContent): Boolean = concealed() == other.concealed()

    data class Text(val text: String, override val isConcealed: Boolean = false) : ClipboardContent {
        override fun concealed() = copy(isConcealed = true)
    }

    class Image(val png: ByteArray, override val isConcealed: Boolean = false) : ClipboardContent {
        override fun concealed() = Image(png, isConcealed = true)

        override fun equals(other: Any?): Boolean =
            this === other || (other is Image && isConcealed == other.isConcealed && png.contentEquals(other.png))

        override fun hashCode(): Int = png.contentHashCode()
    }
}

enum class ClipboardDirection { FROM_COMPUTER, TO_COMPUTER }

/** One line of the clipboard history. [atMillis] is Unix time in milliseconds. */
class ClipboardEntry(
    val id: Long,
    val content: ClipboardContent,
    val atMillis: Long,
    val direction: ClipboardDirection,
)

/** Why a picture was or was not sent to the computer. */
sealed interface ClipboardPush {
    data object Sent : ClipboardPush

    data object NotReady : ClipboardPush

    /** The computer did not declare that it takes pictures. */
    data object Unsupported : ClipboardPush

    data class TooLarge(val bytes: Int) : ClipboardPush
}
