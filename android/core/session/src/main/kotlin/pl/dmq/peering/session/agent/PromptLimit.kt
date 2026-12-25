package pl.dmq.peering.session.agent

import pl.dmq.peering.session.clipboard.ClipboardTextLimit
import pl.dmq.peering.wire.AgentRequest

/** The computer drops a session over a control message past its limit, so a prompt is measured as it goes on the wire. */
object PromptLimit {
    fun fits(sessionID: String, text: String): Boolean {
        val limit = ClipboardTextLimit.MAXIMUM_ENCODED_BYTES
        if (text.toByteArray().size > limit) return false
        return AgentRequest.Queue(sessionID, text).toJson().toByteArray().size <= limit
    }
}
