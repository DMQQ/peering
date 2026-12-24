package pl.dmq.peering.session.controller

import pl.dmq.peering.wire.RemoteCommand
import pl.dmq.peering.wire.SetAudioEnabled

/**
 * Tells the computer of one link whether its sound is wanted, so it stops sending what would be dropped. The first answer
 * on a link is always sent, since a new connection has no memory of the last one.
 */
internal class HostSoundRequest(private val send: (RemoteCommand) -> Unit) {
    private var asked: Boolean? = null

    fun sync(wanted: Boolean) {
        if (wanted == asked) return
        asked = wanted
        send(SetAudioEnabled(wanted))
    }
}
