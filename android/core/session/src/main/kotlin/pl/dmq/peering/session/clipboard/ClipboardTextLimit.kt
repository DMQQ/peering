package pl.dmq.peering.session.clipboard

import pl.dmq.peering.wire.MAX_CONTROL_PAYLOAD
import pl.dmq.peering.wire.PushClipboard

/** The computer drops a session over a control message past its limit, so text is measured as it goes on the wire. */
object ClipboardTextLimit {
    const val MAXIMUM_ENCODED_BYTES = MAX_CONTROL_PAYLOAD - 2 * 1024

    /** The size of the message when [text] is too long to send, else null. */
    fun oversizeBytes(text: String): Int? {
        val raw = text.toByteArray().size
        val sent = if (raw > MAXIMUM_ENCODED_BYTES) raw else PushClipboard(text).toJson().toByteArray().size
        return sent.takeIf { it > MAXIMUM_ENCODED_BYTES }
    }
}
