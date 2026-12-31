package pl.dmq.peering.session.controller

import java.io.IOException
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.channels.SendChannel
import kotlinx.coroutines.flow.Flow
import pl.dmq.peering.session.history.ByteTally
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.FrameDecoder
import pl.dmq.peering.wire.FramingException

/**
 * Cuts the control byte stream into frames and passes them on in order. The frame channel is closed when the stream ends
 * or fails, so whoever reads frames sees the connection end as a closed channel. A malformed frame, or one over the cap
 * [proof] sets, is reported to [onMalformed] before the channel closes, so the end is known by the time a reader sees the
 * closed channel.
 */
internal class ReaderLoop(
    private val bytes: Flow<ByteArray>,
    private val frames: SendChannel<Frame>,
    private val tally: ByteTally,
    private val proof: HostProof,
    private val onMalformed: () -> Unit,
) {
    suspend fun run() {
        val decoder = FrameDecoder()
        try {
            bytes.collect { chunk ->
                tally.addReceived(chunk.size)
                decoder.push(chunk)
                while (true) {
                    decoder.frameLimit = proof.frameLimit
                    frames.send(decoder.nextKnown() ?: break)
                    proof.awaitVerdict()
                }
            }
        } catch (malformed: FramingException) {
            onMalformed()
        } catch (broken: IOException) {
            // The cause goes with the close: whoever reads the frames would otherwise take a broken transport for a host that hung up.
            frames.close(broken)
            throw broken
        } finally {
            frames.close()
        }
    }

    companion object {
        /** Frames waiting for the session. A reader that gets ahead stops reading, which holds the host back, instead of buffering without limit. */
        const val INBOUND_CAPACITY = 256

        fun inbound(): Channel<Frame> = Channel(INBOUND_CAPACITY)
    }
}
