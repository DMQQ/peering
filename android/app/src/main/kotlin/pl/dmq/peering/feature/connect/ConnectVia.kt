package pl.dmq.peering.feature.connect

/** The route a trusted computer is dialled over when the user picks one instead of the best available. */
enum class ConnectVia { Lan, Relay, Tailscale }
