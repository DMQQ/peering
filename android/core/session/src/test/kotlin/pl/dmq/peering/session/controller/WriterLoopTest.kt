package pl.dmq.peering.session.controller

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.history.ByteTally
import pl.dmq.peering.session.ports.ControlTransport
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MAX_CONTROL_PAYLOAD
import pl.dmq.peering.wire.MessageKind

class WriterLoopTest {
    private class RecordingTransport : ControlTransport {
        val writes = mutableListOf<ByteArray>()

        override suspend fun send(bytes: ByteArray) {
            writes += bytes
        }

        override val received: Flow<ByteArray> = emptyFlow()

        override fun close() = Unit

        override fun peerPublicKey(): ByteArray? = null
    }

    @Test
    fun aControlFrameOverTheLimitIsDroppedAndReportedWhileTheOthersAreWritten() = runTest {
        val transport = RecordingTransport()
        val dropped = mutableListOf<Frame>()
        val writer = WriterLoop(transport, ByteTally()) { dropped += it }
        val oversized = Frame(MessageKind.Command, ByteArray(MAX_CONTROL_PAYLOAD + 1))
        val fine = Frame(MessageKind.Command, ByteArray(MAX_CONTROL_PAYLOAD))
        val running = launch { writer.run() }

        writer.enqueue(oversized)
        writer.enqueue(fine)
        writer.flush()
        running.join()

        assertEquals(listOf(oversized), dropped)
        assertEquals(1, transport.writes.size)
    }
}
