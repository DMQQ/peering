package pl.dmq.peering.quic

import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind

/** The native side hands frames over as `kind`, a four byte big endian length, then the payload, one after another. */
internal object QuicFrames {
    fun unpack(packed: ByteArray): List<Frame> {
        val frames = ArrayList<Frame>()
        var offset = 0
        while (offset + HEADER <= packed.size) {
            val kind = MessageKind.fromByte(packed[offset].toInt() and 0xFF)
            val length = (0 until 4).fold(0L) { value, index -> (value shl 8) or (packed[offset + 1 + index].toLong() and 0xFF) }
            val start = offset + HEADER
            val end = start + length
            require(end <= packed.size) { "a frame of $length bytes runs past the end of what was handed over" }
            // A kind this build does not know is skipped, not fatal: the native side already accepted it as a frame.
            if (kind != null) frames += Frame(kind, packed.copyOfRange(start, end.toInt()))
            offset = end.toInt()
        }
        return frames
    }

    private const val HEADER = 5
}
