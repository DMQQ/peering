package pl.dmq.peering.quic

import java.io.ByteArrayOutputStream

/** The relay's TCP framing: each packet is a two byte big-endian length and that many bytes. An empty frame is a bare-token bind. */
internal object RelayStreamFrames {
    val PING = "PEERPING".toByteArray()
    val PONG = "PEERPONG".toByteArray()

    fun frame(packet: ByteArray): ByteArray {
        val length = minOf(packet.size, MAX_FRAME)
        return byteArrayOf((length shr 8).toByte(), length.toByte()) + packet.copyOf(length)
    }

    /** Collects bytes as TCP delivers them and returns each frame once it is whole. */
    class Decoder {
        private var pending = ByteArray(0)

        fun append(bytes: ByteArray, count: Int = bytes.size): List<ByteArray> {
            pending += bytes.copyOf(count)
            val frames = mutableListOf<ByteArray>()
            var start = 0
            while (pending.size - start >= 2) {
                val length = ((pending[start].toInt() and 0xFF) shl 8) or (pending[start + 1].toInt() and 0xFF)
                val end = start + 2 + length
                if (pending.size < end) break
                frames += pending.copyOfRange(start + 2, end)
                start = end
            }
            pending = pending.copyOfRange(start, pending.size)
            return frames
        }
    }

    private const val MAX_FRAME = 0xFFFF
}
