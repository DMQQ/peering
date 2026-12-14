package pl.dmq.peering.ui.wiring

import android.content.Context
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import java.net.Inet4Address
import java.net.NetworkInterface
import pl.dmq.peering.DebugLog

/**
 * Keeps what the phone's networks look like, from the system's callbacks, for the route a dial takes. A refused
 * registration leaves [PhoneNetwork.Unknown], which dials as they did before these inputs existed.
 */
internal class ConnectivityPhoneNetwork(context: Context) {
    private val networks = HashMap<Network, NetworkReading>()
    private var registered = false

    init {
        val connectivity = context.getSystemService(ConnectivityManager::class.java)
        // The default request leaves out VPNs, and a tailnet is one.
        val request = NetworkRequest.Builder().removeCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN).build()
        registered = try {
            connectivity.registerNetworkCallback(request, Callback(connectivity))
            true
        } catch (refused: SecurityException) {
            DebugLog.d(TAG) { "network state refused: $refused" }
            false
        }
    }

    fun current(): PhoneNetwork {
        if (!registered) return PhoneNetwork.Unknown
        val readings = synchronized(networks) { networks.values.toList() }
        return PhoneNetwork.read(readings, tetheringSubnets())
    }

    private inner class Callback(private val connectivity: ConnectivityManager) : ConnectivityManager.NetworkCallback() {
        override fun onCapabilitiesChanged(network: Network, capabilities: NetworkCapabilities) = refresh(network)

        override fun onLinkPropertiesChanged(network: Network, linkProperties: LinkProperties) = refresh(network)

        override fun onLost(network: Network) {
            synchronized(networks) { networks.remove(network) }
        }

        private fun refresh(network: Network) {
            val capabilities = connectivity.getNetworkCapabilities(network) ?: return
            val addresses = connectivity.getLinkProperties(network)?.linkAddresses.orEmpty().mapNotNull { it.address.hostAddress }
            val reading = NetworkReading(
                isLocal = capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                    capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET),
                isVpn = capabilities.hasTransport(NetworkCapabilities.TRANSPORT_VPN),
                addresses = addresses,
            )
            synchronized(networks) { networks[network] = reading }
        }
    }

    private fun tetheringSubnets(): List<Ipv4Subnet> = try {
        NetworkInterface.getNetworkInterfaces()?.toList().orEmpty()
            .filter { it.isUp && isTetheringInterface(it.name) }
            .flatMap { it.interfaceAddresses }
            .filter { it.address is Inet4Address }
            .mapNotNull { Ipv4Subnet.of(it.address.hostAddress.orEmpty(), it.networkPrefixLength.toInt()) }
    } catch (unreadable: java.net.SocketException) {
        DebugLog.d(TAG) { "interfaces unreadable: $unreadable" }
        emptyList()
    }

    private companion object {
        const val TAG = "PhoneNetwork"
    }
}
