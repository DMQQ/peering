package pl.dmq.peering.quic

import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind

/** Hands the frames that arrived on a connection to [onFrame]: one at a time, each after the last was judged, while the peer is unproven. */
internal class InboundFrames(private var peerIsUnproven: Boolean, private val onFrame: (Frame) -> Unit) {
    private var awaitsJudgement = false

    fun judged(handle: Long, provesHost: Boolean) {
        awaitsJudgement = false
        if (provesHost) {
            peerIsUnproven = false
            QuicNative.liftFrameLimit(handle)
        }
    }

    /** On a connection that [isEnding] there is nobody left to wait for, and the last frame may say why it ended. */
    fun deliver(handle: Long, isEnding: Boolean = false) {
        while (isEnding || !awaitsJudgement) {
            val packed = try {
                QuicNative.takeFrame(handle)
            } catch (_: IllegalStateException) {
                QuicNative.close(handle, "unreadable stream")
                null
            } ?: return
            // A kind this build does not know is skipped, not fatal: the native side already accepted it as a frame.
            val kind = MessageKind.fromByte(packed[0].toInt() and 0xFF) ?: continue
            awaitsJudgement = peerIsUnproven
            onFrame(Frame(kind, packed.copyOfRange(1, packed.size)))
        }
    }
}
