package pl.dmq.peering.ui.wiring

import androidx.compose.runtime.MutableIntState
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.Job
import pl.dmq.peering.platform.net.UdpLane
import pl.dmq.peering.session.controller.ConnectTarget
import pl.dmq.peering.session.controller.SessionController
import pl.dmq.peering.session.tabs.GatedVideoSink

/** A session the phone has started, with the datagram socket it owns when it routes through the relay. */
internal class ActiveSession(
    val target: ConnectTarget,
    val controller: SessionController,
    private val lane: UdpLane?,
    val downloads: SessionDownloads,
    private val networkWatch: Job? = null,
    private val foregroundWatch: Job? = null,
    private val gate: GatedVideoSink? = null,
    /** How many times a session lost while the app was away has been started again. */
    val returns: MutableIntState = mutableIntStateOf(0),
) {
    /** Set once the connecting stage has played for this session, so reopening its screen does not cover a running picture again. */
    var coverFinished by mutableStateOf(false)

    /** What the hub is asked to come up on, until it has. */
    var hubRequest by mutableStateOf<HubRequest?>(null)

    /** Only the session on screen streams picture and sound; the others stay connected. */
    fun setShown(shown: Boolean) {
        if (shown) gate?.show() else gate?.hide()
        controller.setPictureEnabled(shown)
        controller.soundWantedChanged()
    }

    /** Whether the computer's displays are dimmed; the computer undoes it on disconnect, as this object does. */
    val privacy = mutableStateOf(false)
    var privacyMode by privacy

    fun close() {
        controller.disconnect()
        networkWatch?.cancel()
        foregroundWatch?.cancel()
        lane?.close()
        downloads.close()
    }
}
