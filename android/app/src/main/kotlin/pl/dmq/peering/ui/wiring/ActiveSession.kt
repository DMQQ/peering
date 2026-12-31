package pl.dmq.peering.ui.wiring

import pl.dmq.peering.feature.sessionmode.SessionMode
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
/** A visit to the screen from a chat, and the mode to put back after it. */
internal data class ChatVisit(val chatId: String, val previousMode: SessionMode)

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

    /** The chat that asked to watch the screen, until the session screen has left for it. */
    var watchRequest by mutableStateOf<String?>(null)

    /** The chat being watched from, while the way back to it is offered. */
    var watching by mutableStateOf<ChatVisit?>(null)

    /** Only the session on screen streams picture and sound; the others stay connected. */
    fun setShown(shown: Boolean) {
        if (shown) gate?.show() else gate?.hide()
        controller.setPictureEnabled(shown)
        controller.soundWantedChanged()
    }

    /** Whether the computer's displays are dimmed; the computer undoes it on disconnect, as this object does. */
    val privacy = mutableStateOf(false)
    var privacyMode by privacy

    /** Closes the session after asking the computer to unpair this phone; whether it was told. */
    suspend fun closeForgetting(): Boolean {
        foregroundWatch?.cancel()
        gate?.hide()
        return try {
            controller.disconnectForgetting()
        } finally {
            close()
        }
    }

    fun close() {
        controller.disconnect()
        networkWatch?.cancel()
        foregroundWatch?.cancel()
        lane?.close()
        downloads.close()
    }
}
