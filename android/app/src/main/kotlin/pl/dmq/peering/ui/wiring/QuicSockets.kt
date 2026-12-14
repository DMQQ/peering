package pl.dmq.peering.ui.wiring

import android.net.ConnectivityManager
import java.io.IOException
import java.net.InetSocketAddress
import java.nio.channels.DatagramChannel
import java.security.Signature
import pl.dmq.peering.platform.net.TlsCredentials
import pl.dmq.peering.quic.KeystoreSigner
import pl.dmq.peering.quic.QuicControlTransport
import pl.dmq.peering.quic.QuicLink
import pl.dmq.peering.quic.RelayRoute
import pl.dmq.peering.session.ports.ControlTransport
import pl.dmq.peering.session.ports.PeerAddress

/**
 * Dials a QUIC connection with this device's Keystore identity. The key never leaves the Keystore: the connection asks it to
 * sign during the handshake. Every socket is bound to the network that is the default now, and a later network gets a socket of
 * its own for the connection to move onto.
 */
class QuicSockets(
    private val credentials: TlsCredentials,
    private val connectivity: ConnectivityManager,
) {
    /** The connection straight to [address], or through the relay at [address] when [relay] is given. Throws [IOException]. */
    suspend fun open(address: PeerAddress, relay: RelayRoute?, timeoutMillis: Long): ControlTransport {
        val peer = InetSocketAddress(address.host, address.port)
        val route = relay?.let { RelayRoute(peer, it.token, it.stream) }
        val link = QuicLink.dial(newChannel(), peer, route, certificate(), signer())
        return QuicControlTransport.open(link, timeoutMillis, newSocket = ::newChannel)
    }

    private fun certificate(): ByteArray = credentials.certificateChain().first().encoded

    /** Signs with the Keystore key; a key the Keystore refuses to use is a failed signature, which fails the handshake. */
    private fun signer() = KeystoreSigner { message ->
        try {
            Signature.getInstance(SIGNATURE).run {
                initSign(credentials.privateKey())
                update(message)
                sign()
            }
        } catch (failure: java.security.GeneralSecurityException) {
            null
        }
    }

    private fun newChannel(): DatagramChannel {
        val channel = DatagramChannel.open()
        try {
            connectivity.activeNetwork?.bindSocket(channel.socket())
            channel.bind(InetSocketAddress(0))
            return channel
        } catch (failure: IOException) {
            channel.close()
            throw failure
        }
    }

    private companion object {
        const val SIGNATURE = "SHA256withECDSA"
    }
}
