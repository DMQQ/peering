package pl.dmq.peering.ui.wiring

import pl.dmq.peering.DebugLog
import java.net.InetSocketAddress
import java.net.Socket
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import pl.dmq.peering.platform.net.TlsFactory
import pl.dmq.peering.quic.RelayRoute
import pl.dmq.peering.session.controller.ControlConnector
import pl.dmq.peering.session.controller.ControlRoute
import pl.dmq.peering.session.ports.ControlTransport
import pl.dmq.peering.session.ports.PeerAddress

/**
 * Dials the control connection over QUIC, which carries the picture and sound too, and over TLS on TCP when QUIC does not answer
 * (a network that drops UDP, or a host that has no QUIC). The local picture lane is TLS: only a TLS session has one.
 */
internal class ControlSockets(private val tls: TlsFactory, private val quic: QuicSockets) : ControlConnector {
    override suspend fun open(route: ControlRoute): ControlTransport = withContext(Dispatchers.IO) {
        val transport = when (route) {
            is ControlRoute.Direct -> quicOrElse("directly") { quic.open(route.address, relay = null, QUIC_DIRECT_TIMEOUT_MS) } ?: openDirect(route.address)
            is ControlRoute.Video -> openDirect(route.address)
            is ControlRoute.Relayed -> quicOrElse("through the relay") {
                quic.open(route.video, RelayRoute(
                    InetSocketAddress(route.video.host, route.video.port),
                    route.videoToken,
                    stream = InetSocketAddress(route.handoff.address.host, route.handoff.address.port),
                ),
                QUIC_RELAY_TIMEOUT_MS,
            )
            } ?: openRelayed(route)
        }
        // A blocking connect cannot be interrupted, so a session ended meanwhile would otherwise leave this socket open.
        try {
            ensureActive()
        } catch (cancelled: CancellationException) {
            transport.close()
            throw cancelled
        }
        transport
    }

    /** The QUIC connection, or null when it did not come up, which sends the caller to TLS. A cancelled dial is not a failure. */
    private suspend fun quicOrElse(how: String, dial: suspend () -> ControlTransport): ControlTransport? {
        DebugLog.d(TAG) { "connecting over QUIC $how" }
        return try {
            dial()
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            DebugLog.w(TAG, { "QUIC $how did not come up, trying TLS" })
            null
        }
    }

    private fun openDirect(address: PeerAddress): ControlTransport {
        DebugLog.d(TAG) { "connecting directly" }
        return try {
            tls.open(address.host, address.port, pin = null, firstPairing = true, timeoutMs = TIMEOUT_MS)
        } catch (failure: Exception) {
            DebugLog.w(TAG, { "connecting directly failed" })
            throw failure
        }
    }

    private fun openRelayed(route: ControlRoute.Relayed): ControlTransport {
        val address = route.handoff.address
        val raw = Socket()
        try {
            raw.connect(InetSocketAddress(address.host, address.port), TIMEOUT_MS)
        } catch (failure: Exception) {
            raw.close()
            throw failure
        }
        return tls.openOverToken(raw, route.handoff.token, address.host, address.port, pin = null, firstPairing = true, timeoutMs = TIMEOUT_MS)
    }

    // The session layer compares the key the transport observed with the stored pin before it trusts the host.
    private companion object {
        const val TIMEOUT_MS = 10_000

        /** Short on the LAN, where an answer comes in milliseconds, so a host without QUIC is not kept waiting. */
        const val QUIC_DIRECT_TIMEOUT_MS = 2_500L
        const val QUIC_RELAY_TIMEOUT_MS = 6_000L
        const val TAG = "PeeringConnect"
    }
}
