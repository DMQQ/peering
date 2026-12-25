package pl.dmq.peering.ui.wiring

import java.io.IOException
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.NetworkInterface
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import pl.dmq.peering.session.path.InterfaceAddress
import pl.dmq.peering.session.path.PhoneAddresses

/** The phone's own interfaces, and the address its packets to the internet leave from. */
internal object PhoneAddressReader {
    suspend fun read(): PhoneAddresses = withContext(Dispatchers.IO) { PhoneAddresses(interfaces(), sendingAddress()) }

    private fun interfaces(): List<InterfaceAddress> = try {
        NetworkInterface.getNetworkInterfaces()?.asSequence().orEmpty()
            .filter { it.isUp && !it.isLoopback }
            .flatMap { network -> network.inetAddresses.asSequence().mapNotNull { it.hostAddress?.let { host -> InterfaceAddress(network.name, host) } } }
            .toList()
    } catch (failure: IOException) {
        emptyList()
    }

    /** A UDP connect only asks the routing table; nothing is sent. Null with no IPv6 route. */
    private fun sendingAddress(): String? = try {
        DatagramSocket().use { socket ->
            socket.connect(InetSocketAddress(InetAddress.getByName(PUBLIC_IPV6), PUBLIC_PORT))
            socket.localAddress?.hostAddress
        }
    } catch (failure: IOException) {
        null
    }

    private const val PUBLIC_IPV6 = "2001:4860:4860::8888"
    private const val PUBLIC_PORT = 443
}
