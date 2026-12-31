package pl.dmq.peering.session.controller

import kotlinx.coroutines.delay
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.ServerHello
import pl.dmq.peering.wire.TerminalRequest
import kotlin.time.Duration.Companion.milliseconds

/** For a person who pressed Forget: the host unpairs this phone too, which takes its push token along. A host that does not know the request is told only to forget the token. */
internal object ForgetRequest {
    /** The request and the goodbye travel on separate QUIC streams and the host closes on the goodbye, so a goodbye sent at once can overtake the request. */
    private val SETTLE = 300.milliseconds

    fun frame(hello: ServerHello): Frame =
        if (hello.unpairsOnRequest == true) {
            Frame(MessageKind.Unpair, ByteArray(0))
        } else {
            Frame(MessageKind.TerminalRequest, TerminalRequest.RegisterPushToken("").toJson().toByteArray(Charsets.UTF_8))
        }

    /** Whether the request left. The connection may be closed once this returns. */
    suspend fun send(hello: ServerHello, writer: WriterLoop): Boolean {
        val sent = writer.write(frame(hello))
        if (sent) delay(SETTLE)
        return sent
    }
}
