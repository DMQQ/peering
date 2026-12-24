package pl.dmq.peering.feature.connect

import pl.dmq.peering.session.relay.RelayAnswers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flowOf

/** What the relay and the live session say about the hosts. */
interface PresenceSource {
    /** The paired hosts the relay reports as up. */
    fun onlineHostIds(): Flow<Set<String>>

    /** The host this device is connected to now, or null. */
    fun connectedHostId(): Flow<String?>

    /** Whether any session is open, connecting included, which is when pairing a second computer would collide with it. */
    fun hasOpenSession(): Flow<Boolean> = flowOf(false)

    /** What the relay last said about each paired host, and whether it could be asked. */
    fun relayAnswers(): Flow<RelayAnswers> = flowOf(RelayAnswers())
}
