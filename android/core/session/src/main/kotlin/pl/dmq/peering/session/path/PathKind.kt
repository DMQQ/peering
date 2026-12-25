package pl.dmq.peering.session.path

/** How the picture reaches the phone. [rank] orders them, higher is better. [badge] is a product name, the same in every language. */
enum class PathKind(val rank: Int, val badge: String) {
    LAN(4, "LAN"),
    IPV6(3, "P2P"),
    FORWARD(2, "P2P"),
    PUNCHED(2, "P2P"),
    TAILNET(1, "Tailscale"),
    RELAY(0, "RELAY"),
}
