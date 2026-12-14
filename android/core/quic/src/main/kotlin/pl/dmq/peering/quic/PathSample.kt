package pl.dmq.peering.quic

/** What the connection has measured about the path in use now. */
data class PathSample(
    val roundTripNanos: Long,
    val minimumRoundTripNanos: Long,
    val congestionWindowBytes: Long,
    val deliveryRateBytesPerSecond: Long,
    val bandwidthBytesPerSecond: Long,
    val lostBytes: Long,
    val sentBytes: Long,
    val datagramBacklogBytes: Long,
)
