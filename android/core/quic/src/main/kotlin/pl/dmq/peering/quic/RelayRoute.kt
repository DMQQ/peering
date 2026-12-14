package pl.dmq.peering.quic

import java.net.InetSocketAddress

/**
 * The relay's UDP port and this end's 16 byte token, which the relay forwards by and strips: it goes on every packet sent there.
 * [stream] is the relay's TCP port, where packets go instead when UDP to the relay is blocked.
 */
class RelayRoute(val address: InetSocketAddress, token: ByteArray, val stream: InetSocketAddress? = null) {
    val token: ByteArray = token.copyOf()

    init {
        require(token.size == TOKEN_SIZE) { "a relay token is $TOKEN_SIZE bytes" }
    }

    private companion object {
        const val TOKEN_SIZE = 16
    }
}
