package pl.dmq.peering.session.path

internal fun address(text: String) = checkNotNull(Candidate.parse(text)) { text }

internal val RELAY = address("65.21.127.107:3479")
internal val PEER = address("203.0.113.7:50000")
internal val LAN_MAC = address("192.168.1.20:51515")
internal val MAC_IPV6 = address("2001:db8:1::10:51515")

internal fun dialer(startsOnRelay: Boolean = true) = DirectPathPolicy(RELAY, startsOnRelay, now = 0.0)

internal fun List<PathAction>.echoes() = filterIsInstance<PathAction.Echo>()
