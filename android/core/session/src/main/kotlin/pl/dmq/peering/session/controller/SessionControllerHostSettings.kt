package pl.dmq.peering.session.controller

import pl.dmq.peering.wire.HostSettings
import pl.dmq.peering.wire.SetHostSettings

/** Remembers the phone's own stream choices in [patch] and, when the computer takes settings, shows and sends it. */
fun SessionController.changeHostSettings(patch: HostSettings) {
    ports.streamChoices.remember(patch)
    val live = link ?: return
    if (!send(SetHostSettings(patch))) return
    live.reports.showPatch(patch)
    publish(live)
}

/** Asks the computer to report its settings again: the answer to a patch that changes nothing. */
fun SessionController.refreshHostSettings(): Boolean = send(SetHostSettings(HostSettings()))
