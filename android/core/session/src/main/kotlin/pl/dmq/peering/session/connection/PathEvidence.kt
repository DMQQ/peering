package pl.dmq.peering.session.connection

/** What the path itself says, where the transport counts its packets. All null is a session judged by its pongs alone. Seconds. */
data class PathEvidence(
    /** Since a packet of any kind last arrived on the connection. */
    val transportQuietFor: Double? = null,
    val roundTrip: Double? = null,
    /** Since the session became ready. */
    val settledFor: Double? = null,
)
