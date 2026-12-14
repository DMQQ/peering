package pl.dmq.peering.wire

/** How large a control message, and the names a hello carries, may be. The Mac refuses an oversized message unread. */
object ControlPayloadSize {
    /** The longest client id or device name a hello may carry, in UTF-8 bytes. */
    const val IDENTIFIER_LIMIT = 256

    fun fits(payload: ByteArray, limit: Int = MAX_CONTROL_PAYLOAD): Boolean = payload.size <= limit

    fun fitsIdentifier(text: String): Boolean = text.toByteArray(Charsets.UTF_8).size <= IDENTIFIER_LIMIT

    /** [text] cut to at most [IDENTIFIER_LIMIT] UTF-8 bytes without splitting a character, so a long device name is shortened instead of refused. */
    fun clampedIdentifier(text: String): String {
        if (fitsIdentifier(text)) return text
        var end = text.length
        while (end > 0 && !fitsIdentifier(text.substring(0, end))) end -= 1
        if (end > 0 && text[end - 1].isHighSurrogate()) end -= 1
        return text.substring(0, end)
    }
}
