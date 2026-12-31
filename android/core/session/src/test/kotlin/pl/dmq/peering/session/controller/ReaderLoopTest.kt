package pl.dmq.peering.session.controller

import java.io.IOException
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.history.ByteTally
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.FrameEncoder
import pl.dmq.peering.wire.MAX_FRAME_LENGTH
import pl.dmq.peering.wire.MessageKind

class ReaderLoopTest {
    private val proven = HostProof().apply { judged(provesHost = true) }

    /** Reads [frames] as one chunk, giving each the verdict [provesHost] has for it, and reports whether the stream was called malformed. */
    private suspend fun read(vararg frames: Frame, provesHost: (Frame) -> Boolean): Pair<List<Frame>, Boolean> = coroutineScope {
        val out = Channel<Frame>(Channel.UNLIMITED)
        val proof = HostProof()
        var malformed = false
        val bytes = frames.map { FrameEncoder.encode(it.kind, it.payload) }.reduce(ByteArray::plus)
        launch { ReaderLoop(flowOf(bytes), out, ByteTally(), proof) { malformed = true }.run() }
        buildList {
            for (frame in out) {
                add(frame)
                proof.judged(provesHost(frame))
            }
        } to malformed
    }

    private val small = Frame(MessageKind.Notice, "{}".toByteArray())

    @Test
    fun aFrameOfExactlyTheLimitIsReadFromAHostNotYetProvenAndOneByteMoreEndsTheStream() = runTest {
        val atLimit = Frame(MessageKind.Notice, ByteArray(64 * 1024 - 1))
        val over = Frame(MessageKind.Notice, ByteArray(64 * 1024))

        assertEquals(listOf(atLimit) to false, read(atLimit) { false })
        assertEquals(listOf(small) to true, read(small, over, small) { false })
    }

    @Test
    fun aPictureFrameIsNoExceptionBeforeTheProof() = runTest {
        assertEquals(emptyList<Frame>() to true, read(Frame(MessageKind.VideoFrame, ByteArray(64 * 1024 * 4))) { false })
    }

    @Test
    fun aLargeFrameRightBehindTheOneThatProvesTheHostIsRead() = runTest {
        val hello = Frame(MessageKind.ServerHello, "{}".toByteArray())
        val catalogue = Frame(MessageKind.Catalog, ByteArray(64 * 1024 * 3))

        assertEquals(listOf(hello, catalogue, catalogue) to false, read(hello, catalogue, catalogue) { it.kind == MessageKind.ServerHello })
    }

    @Test
    fun aFrameOfAKindThisBuildHasNoNameForIsSteppedOverAndTheFramesEitherSideArrive() = runTest {
        val before = Frame(MessageKind.Notice, "{}".toByteArray())
        val after = Frame(MessageKind.FrontmostApp, "{}".toByteArray())
        val newer = byteArrayOf(0, 0, 0, 3, 0x7E, 1, 2)
        val out = Channel<Frame>(Channel.UNLIMITED)
        var malformed = false

        ReaderLoop(flowOf(FrameEncoder.encode(before.kind, before.payload) + newer, FrameEncoder.encode(after.kind, after.payload)), out, ByteTally(), proven) { malformed = true }.run()

        assertEquals(listOf(before, after), buildList { for (frame in out) add(frame) })
        assertFalse(malformed)
    }

    @Test
    fun aFrameOfAnUnknownKindDeclaringMoreThanTheLimitStillEndsTheStreamAsMalformed() = runTest {
        val declared = MAX_FRAME_LENGTH + 1
        val header = byteArrayOf((declared ushr 24).toByte(), (declared ushr 16).toByte(), (declared ushr 8).toByte(), declared.toByte(), 0x7E)
        val out = Channel<Frame>(Channel.UNLIMITED)
        var malformed = false

        ReaderLoop(flowOf(header, FrameEncoder.encode(MessageKind.Notice, "{}".toByteArray())), out, ByteTally(), proven) { malformed = true }.run()

        assertTrue(malformed)
        assertEquals(emptyList<Frame>(), buildList { for (frame in out) add(frame) })
    }

    @Test
    fun aBrokenTransportIsToldApartFromAHostThatHungUp() = runTest {
        val out = Channel<Frame>(Channel.UNLIMITED)
        val broken = flow<ByteArray> { throw IOException("connection reset") }

        assertThrows(IOException::class.java) { runBlocking { ReaderLoop(broken, out, ByteTally(), proven) { }.run() } }

        assertTrue(out.receiveCatching().exceptionOrNull() is IOException)
    }

    @Test
    fun theInboundChannelStopsTheReaderWhenFullAndResumesWhenDrained() = runTest {
        val total = ReaderLoop.INBOUND_CAPACITY + 50
        val frame = FrameEncoder.encode(MessageKind.Notice, "{}".toByteArray())
        val inbound = ReaderLoop.inbound()
        val reading = launch { ReaderLoop(flowOf(*Array(total) { frame }), inbound, ByteTally(), proven) { }.run() }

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
