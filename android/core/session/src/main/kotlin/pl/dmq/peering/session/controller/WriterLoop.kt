package pl.dmq.peering.session.controller

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.withTimeoutOrNull
import pl.dmq.peering.session.history.ByteTally
import pl.dmq.peering.session.ports.ControlTransport
import pl.dmq.peering.wire.ControlPayloadSize
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.FrameEncoder
import kotlin.time.Duration.Companion.seconds

/**
 * Writes frames to the control connection in the order they were queued. Queueing never waits, so the handshake, the
 * pings and the coalesced commands can all queue from one thread. A frame queued after the link ends is dropped with it.
 */
internal class WriterLoop(
    private val transport: ControlTransport,
    private val tally: ByteTally,
    private val onDropped: (Frame) -> Unit = {},
) {
    private class Queued(val frame: Frame, val written: CompletableDeferred<Unit>? = null)

    private val outbound = Channel<Queued>(Channel.UNLIMITED)

    /** A payload over the control limit is dropped here: the Mac treats it as malformed and ends the session, and the resume then replays it. */
    fun enqueue(frame: Frame) {
        if (!ControlPayloadSize.fits(frame.payload)) return onDropped(frame)
        outbound.trySend(Queued(frame))
    }

    /** Queues [frame] and waits until the connection took it. False when it did not within [FLUSH_LIMIT]. */
    suspend fun write(frame: Frame): Boolean {
        val written = CompletableDeferred<Unit>()
        outbound.trySend(Queued(frame, written))
        return withTimeoutOrNull(FLUSH_LIMIT) { written.await() } != null
    }

    private val drained = CompletableDeferred<Unit>()

    suspend fun run() {
        try {
            for (queued in outbound) {
                val bytes = FrameEncoder.encode(queued.frame.kind, queued.frame.payload)
                transport.send(bytes)
                queued.written?.complete(Unit)
                tally.addSent(bytes.size)
            }
        } finally {
            drained.complete(Unit)
        }
    }

    /** Lets what is queued reach the connection, for at most [FLUSH_LIMIT], so a last word is not lost to the close. */
    suspend fun flush() {
        outbound.close()
        withTimeoutOrNull(FLUSH_LIMIT) { drained.await() }
    }

    private companion object {
        val FLUSH_LIMIT = 1.seconds
    }
}
