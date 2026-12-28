package pl.dmq.peering.session.controller

import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.history.ByteTally
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.FrameEncoder
import pl.dmq.peering.wire.MAX_CONTROL_PAYLOAD
import pl.dmq.peering.wire.MAX_FRAME_LENGTH
import pl.dmq.peering.wire.MessageKind

class ReaderLoopTest {
    private suspend fun read(vararg frames: Frame, limitApplies: Boolean = true): List<Frame> {
        val out = Channel<Frame>(Channel.UNLIMITED)
        val bytes = frames.map { FrameEncoder.encode(it.kind, it.payload) }
        ReaderLoop(flowOf(*bytes.toTypedArray()), out, ByteTally(), { limitApplies }) { }.run()
        return buildList { for (frame in out) add(frame) }
    }

    @Test
    fun aControlPayloadOverSixtyFourKibIsDroppedAndTheNextFrameStillArrives() = runTest {
        val oversize = Frame(MessageKind.AgentEvent, ByteArray(MAX_CONTROL_PAYLOAD + 1))
        val small = Frame(MessageKind.Notice, "{}".toByteArray())

        assertEquals(listOf(small), read(oversize, small))
    }

    @Test
    fun aLargeControlPayloadIsKeptOnceTheHandshakeIsDone() = runTest {
        val catalogue = Frame(MessageKind.Catalog, ByteArray(MAX_CONTROL_PAYLOAD * 3))

        assertEquals(listOf(catalogue), read(catalogue, limitApplies = false))
    }

    @Test
    fun aPayloadOfExactlySixtyFourKibIsKept() = runTest {
        val limit = Frame(MessageKind.AgentEvent, ByteArray(MAX_CONTROL_PAYLOAD))

        assertEquals(listOf(limit), read(limit))
    }

    @Test
    fun aFortyKibTerminalOrAgentChunkIsKeptBeforeAndAfterTheHandshake() = runTest {
        val terminal = Frame(MessageKind.TerminalEvent, ByteArray(40 * 1024))
        val agent = Frame(MessageKind.AgentEvent, ByteArray(40 * 1024))

        assertEquals(listOf(terminal, agent), read(terminal, agent))
        assertEquals(listOf(terminal, agent), read(terminal, agent, limitApplies = false))
    }

    @Test
    fun aPictureFrameLargerThanSixtyFourKibIsKept() = runTest {
        val picture = Frame(MessageKind.VideoFrame, ByteArray(MAX_CONTROL_PAYLOAD * 4))

        assertEquals(listOf(picture), read(picture))
    }

    @Test
    fun aFrameOfAKindThisBuildHasNoNameForIsSteppedOverAndTheFramesEitherSideArrive() = runTest {
        val before = Frame(MessageKind.Notice, "{}".toByteArray())
        val after = Frame(MessageKind.FrontmostApp, "{}".toByteArray())
        val newer = byteArrayOf(0, 0, 0, 3, 0x7E, 1, 2)
        val out = Channel<Frame>(Channel.UNLIMITED)
        var malformed = false

        ReaderLoop(flowOf(FrameEncoder.encode(before.kind, before.payload) + newer, FrameEncoder.encode(after.kind, after.payload)), out, ByteTally()) { malformed = true }.run()

        assertEquals(listOf(before, after), buildList { for (frame in out) add(frame) })
        assertFalse(malformed)
    }

    @Test
    fun aFrameOfAnUnknownKindDeclaringMoreThanTheLimitStillEndsTheStreamAsMalformed() = runTest {
        val declared = MAX_FRAME_LENGTH + 1
        val header = byteArrayOf((declared ushr 24).toByte(), (declared ushr 16).toByte(), (declared ushr 8).toByte(), declared.toByte(), 0x7E)
        val out = Channel<Frame>(Channel.UNLIMITED)
        var malformed = false

        ReaderLoop(flowOf(header, FrameEncoder.encode(MessageKind.Notice, "{}".toByteArray())), out, ByteTally()) { malformed = true }.run()

        assertTrue(malformed)
        assertEquals(emptyList<Frame>(), buildList { for (frame in out) add(frame) })
    }

    @Test
    fun theInboundChannelStopsTheReaderWhenFullAndResumesWhenDrained() = runTest {
        val total = ReaderLoop.INBOUND_CAPACITY + 50
        val frame = FrameEncoder.encode(MessageKind.Notice, "{}".toByteArray())
        val inbound = ReaderLoop.inbound()
        val reading = launch { ReaderLoop(flowOf(*Array(total) { frame }), inbound, ByteTally()) { }.run() }

        runCurrent()
        assertTrue(reading.isActive)

        var received = 0
        for (arrived in inbound) {
            received += 1
            if (received == total) break
        }
        reading.join()
        assertEquals(total, received)
    }
}
