package pl.dmq.peering.feature.connect

/** Which routes a dial to one computer would have now. */
data class RouteOffers(val lan: Boolean = false, val relay: Boolean = false, val tailscale: Boolean = false)

/** What a card asks about its computer when it is drawn or its menu opens: none of it is part of the list. */
data class MacFacts(
    val offers: RouteOffers = RouteOffers(),
    val lastUsedMillis: Long? = null,
    val allowsRelay: Boolean = true,
)
