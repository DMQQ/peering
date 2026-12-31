package pl.dmq.peering.session.controller

import kotlinx.coroutines.channels.Channel
import pl.dmq.peering.wire.MAX_FRAME_LENGTH
import pl.dmq.peering.wire.UNPROVEN_PEER_FRAME_LIMIT

/**
 * Whether the host at the other end has shown who it is. Until then it sends hellos and pairing steps, a few hundred bytes
 * each: uncapped, whatever answered the dial could have this phone buffer 16 MiB. The reader waits for the verdict on each
 * frame before it reads the next one, since a proved host's catalogue and wallpaper are right behind the frame that proves it.
 */
internal class HostProof(private val onJudged: (provesHost: Boolean) -> Unit = {}) {
    private val verdicts = Channel<Unit>(Channel.UNLIMITED)

    @Volatile private var isProven = false

    val frameLimit: Long get() = if (isProven) MAX_FRAME_LENGTH else UNPROVEN_PEER_FRAME_LIMIT

    /** Call once for each frame read from a host not yet proven. */
    fun judged(provesHost: Boolean) {
        if (provesHost) isProven = true
        onJudged(provesHost)
        verdicts.trySend(Unit)
    }

    suspend fun awaitVerdict() {
        if (!isProven) verdicts.receive()
    }
}
