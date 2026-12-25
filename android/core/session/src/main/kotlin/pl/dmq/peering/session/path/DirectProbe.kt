package pl.dmq.peering.session.path

/**
 * A twelve byte question and its answer, sent beside QUIC on the same socket, to find out whether an address reaches the
 * computer before quiche is asked to validate a path to it. The first byte is zero, so no QUIC stack reads them.
 */
object DirectProbe {
    private val REQUEST_TAG = byteArrayOf(0x00, 0x50, 0x51, 0x01)
    private val REPLY_TAG = byteArrayOf(0x00, 0x50, 0x51, 0x02)
    private const val LENGTH = 12

    fun request(random: (Int) -> ByteArray): ByteArray = REQUEST_TAG + random(LENGTH - REQUEST_TAG.size)

    /** The answer to [packet], or null when it is not one of these questions. */
    fun reply(packet: ByteArray): ByteArray? {
        if (packet.size != LENGTH || !startsWith(packet, REQUEST_TAG)) return null
        return REPLY_TAG + packet.copyOfRange(REQUEST_TAG.size, LENGTH)
    }

    fun isReply(packet: ByteArray): Boolean = packet.size == LENGTH && startsWith(packet, REPLY_TAG)

    /** Whether [reply] answers [request]: the random tail comes back unchanged. */
    fun answers(reply: ByteArray, request: ByteArray): Boolean =
        isReply(reply) && reply.copyOfRange(REPLY_TAG.size, LENGTH).contentEquals(request.copyOfRange(REQUEST_TAG.size, LENGTH))

    private fun startsWith(packet: ByteArray, tag: ByteArray): Boolean = tag.indices.all { packet[it] == tag[it] }
}
