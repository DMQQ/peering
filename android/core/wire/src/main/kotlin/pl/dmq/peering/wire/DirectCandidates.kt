package pl.dmq.peering.wire

import kotlinx.serialization.Serializable

/** Addresses, each `host:port`, at which the sender can be reached without the relay. The Mac announces the ones it holds on its networks. */
@Serializable
data class DirectCandidates(val addresses: List<String>)
