package pl.dmq.peering.wire

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Test

class UnknownFrameKindTest {
    private val before = Frame(MessageKind.TextFocus, "before".toByteArray())
    private val after = Frame(MessageKind.FieldState, "after".toByteArray())
    private val newer = wireFrame(0x7E, "from a newer build".toByteArray())

    /** A frame as a newer host would put it on the wire, with a kind byte this build may have no name for. */
    private fun wireFrame(rawKind: Int, payload: ByteArray = ByteArray(0)): ByteArray {
        val length = payload.size + 1
        return byteArrayOf((length ushr 24).toByte(), (length ushr 16).toByte(), (length ushr 8).toByte(), length.toByte(), rawKind.toByte()) + payload
    }

    private fun encoded(frame: Frame): ByteArray = FrameEncoder.encode(frame.kind, frame.payload)

    private fun FrameDecoder.drainKnown(): List<Frame> = generateSequence { nextKnown() }.toList()

    @Test
    fun isSteppedOverAndTheFramesEitherSideOfItAreDelivered() {
        val decoder = FrameDecoder()
        decoder.push(encoded(before) + newer + encoded(after))

        assertEquals(listOf(before, after), decoder.drainKnown())
        assertEquals(0, decoder.buffered)
    }

    @Test
    fun isSteppedOverWhenItArrivesInPieces() {
        val decoder = FrameDecoder()
        val frames = mutableListOf<Frame>()
        for (byte in encoded(before) + newer + newer + encoded(after)) {
            decoder.push(byteArrayOf(byte))
            frames += decoder.drainKnown()
        }

        assertEquals(listOf(before, after), frames)
    }

    @Test
    fun leavesNothingBehindWhenItIsTheLastThingSent() {
        val decoder = FrameDecoder()
        decoder.push(newer)

        assertNull(decoder.nextKnown())
        assertEquals(0, decoder.buffered)
    }

    @Test
    fun isStillHeldToTheFrameLimit() {
        val decoder = FrameDecoder()
        val declared = MAX_FRAME_LENGTH + 1
        decoder.push(byteArrayOf((declared ushr 24).toByte(), (declared ushr 16).toByte(), (declared ushr 8).toByte(), declared.toByte(), 0x7E))

        val error = assertThrows(FrameTooLarge::class.java) { decoder.nextKnown() }
        assertEquals(declared, error.declared)
    }

    @Test
    fun doesNotExcuseBytesThatAreNotFramesAtAll() {
        val decoder = FrameDecoder()
        decoder.push(newer + byteArrayOf(0, 0, 0, 0, 0x7E))

        assertThrows(ZeroLength::class.java) { decoder.drainKnown() }
    }

    @Test
    fun isStillRefusedByTheStrictReadThatSplitsWhatThisEndSends() {
        val decoder = FrameDecoder()
        decoder.push(newer)

        assertEquals(0x7E, assertThrows(UnknownKind::class.java) { decoder.next() }.byte)
    }
}
