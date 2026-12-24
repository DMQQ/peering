package pl.dmq.peering.session.controller

import pl.dmq.peering.session.history.SessionRecord
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds

/**
 * A phone's Wi-Fi radio dozes between packets, and a ping a second is just often enough to pay the wake-up each time. A
 * packet every 150 ms keeps it awake; only on the local network, where it costs nothing but battery.
 */
internal object LanKeepAlive {
    private val INTERVAL = 150.milliseconds

    fun interval(quic: Boolean, path: SessionRecord.Path): Duration? = INTERVAL.takeIf { quic && path == SessionRecord.Path.LAN }
}
