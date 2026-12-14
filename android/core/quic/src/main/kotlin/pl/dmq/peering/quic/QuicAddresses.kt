package pl.dmq.peering.quic

import java.net.Inet6Address
import java.net.InetSocketAddress
import java.nio.channels.DatagramChannel

/** `host:port` as the native side parses it: an IPv6 literal in brackets, no scope. */
internal fun InetSocketAddress.text(): String {
    val host = address?.hostAddress?.substringBefore('%') ?: hostString
    return if (address is Inet6Address) "[$host]:$port" else "$host:$port"
}

internal fun DatagramChannel.localText(): String = (localAddress as InetSocketAddress).text()

internal fun parse(text: String): InetSocketAddress? {
    val separator = text.lastIndexOf(':')
    if (separator <= 0) return null
    val port = text.substring(separator + 1).toIntOrNull() ?: return null
    val host = text.substring(0, separator).removePrefix("[").removeSuffix("]")
    return runCatching { InetSocketAddress(java.net.InetAddress.getByName(host), port) }.getOrNull()
}
