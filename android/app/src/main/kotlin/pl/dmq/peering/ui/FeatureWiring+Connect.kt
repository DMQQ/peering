package pl.dmq.peering.ui

import pl.dmq.peering.feature.connect.ConnectVia
import pl.dmq.peering.feature.share.LastComputer
import pl.dmq.peering.session.controller.ConnectTarget
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.unlock.MacUnlockGate
import pl.dmq.peering.ui.wiring.ActiveSession
import pl.dmq.peering.ui.wiring.WakeBroadcast
import pl.dmq.peering.ui.wiring.hasNoRoute
import pl.dmq.peering.ui.wiring.pairedTarget
import pl.dmq.peering.widget.WidgetLink

/**
 * Starts a session with a paired Mac, over the local network when it is seen there. False when none was started: with
 * [mayWait], one nothing can reach yet is looked for instead, which its card on the Connect tab says.
 */
internal fun FeatureWiring.connectPaired(hostId: String, mayWait: Boolean = true): Boolean {
    val target = pairedTarget(
        hostId,
        discovery.addressOf(hostId),
        lanAddresses.addressOf(hostId),
        devicePrefs.prefs.value.allowsRelay,
        phoneNetwork.current(),
        tailnetAddresses.addressOf(hostId),
        hotspotAddresses.addressOf(hostId),
    )
    if (mayWait && target.hasNoRoute) {
        waiting.begin(hostId)
        return false
    }
    return dial(target) != null
}

/** The name a computer is shown by: the one the person gave it, else the one it calls itself. */
internal fun FeatureWiring.displayName(hostId: String): String? = aliases.names.value[hostId] ?: hostNames.known.value[hostId]?.name

/** The paired computer a share goes to first when no session is open. */
internal fun FeatureWiring.lastComputer(): String? =
    LastComputer.of(holder.active.value?.target?.hostId, sessionRecords.records.value, pins.hostIds().toSet())

/** Whether a session is running that a link to end would cut off. */
internal fun FeatureWiring.hasLiveSession(): Boolean {
    val phase = holder.active.value?.controller?.state?.value?.phase ?: return false
    return phase !is SessionPhase.Failed && phase != SessionPhase.Ended
}

/** Whether any SSH shell is open that a link to close them would cut off. */
internal fun FeatureWiring.hasLiveShells(): Boolean = ssh.servers.live.value.any { !it.isOver }

/** Opens the session already running with [hostId] when there is one, else starts a new one. False when there is no session to show; see [connectPaired]. */
internal fun FeatureWiring.connectOrResume(hostId: String, mayWait: Boolean = true): Boolean = isLiveWith(hostId) || connectPaired(hostId, mayWait)

private fun FeatureWiring.isLiveWith(hostId: String) = holder.active.value?.target?.hostId == hostId && hasLiveSession()

/** The sheet at once when the session on screen already says it is locked, else as soon as one does. */
private fun FeatureWiring.offerUnlock(hostId: String) {
    val notice = holder.active.value?.takeIf { it.target.hostId == hostId }?.controller?.state?.value?.hostNotice
    if (MacUnlockGate.isLocked(notice)) macUnlock.show(hostId) else macUnlock.request(hostId)
}

/** Opens the computer a widget tap named, or the one last used. Only a paired computer is dialled, except that a computer's own link may start pairing with it. */
internal fun FeatureWiring.openFromWidget(link: WidgetLink) {
    if (link is WidgetLink.Disconnect) {
        holder.end()
        return
    }
    if (link is WidgetLink.EndShells) {
        ssh.servers.closeAll()
        return
    }
    val hostId = link.targetHostId ?: holder.active.value?.target?.hostId ?: return
    if (hostId !in pins.hostIds()) {
        // Pairing still has both screens compare six digits, so a link from outside may start it.
        if (link is WidgetLink.Device && devicePrefs.prefs.value.allowsRelay) {
            startPairing(hostId)?.let { pendingSessionView.value = true }
        }
        return
    }
    if (link is WidgetLink.Wake && !isLiveWith(hostId)) wakeHost(hostId)
    if (link is WidgetLink.Unlock) offerUnlock(hostId)
    if (!connectOrResume(hostId)) return
    if (link is WidgetLink.Chat) holder.active.value?.controller?.agentChat?.select(link.chatId)
    pendingSessionView.value = true
}

/** Dials a paired Mac over the one route the user chose. */
internal fun FeatureWiring.connectPairedVia(hostId: String, via: ConnectVia) {
    val target = when (via) {
        ConnectVia.Lan -> pairedTarget(hostId, discovery.addressOf(hostId), lanAddresses.addressOf(hostId), relayAllowed = false, phone = phoneNetwork.current(), rememberedHotspot = hotspotAddresses.addressOf(hostId))
        ConnectVia.Relay -> ConnectTarget.Paired(hostId, null, null, relayAllowed = true, relayChosen = true)
        ConnectVia.Tailscale -> ConnectTarget.Paired(hostId, null, null, relayAllowed = false, tailnet = tailnetAddresses.addressOf(hostId))
    }
    dial(target)
}

/** Broadcasts the wake packet to each hardware address kept for [hostId]; null when none is kept, else how many were readable. */
internal fun FeatureWiring.wakeHost(hostId: String): Int? {
    val addresses = hostMacs.of(hostId).takeIf { it.isNotEmpty() } ?: return null
    return WakeBroadcast.send(addresses)
}

internal fun FeatureWiring.startPairing(hostId: String) =
    dial(ConnectTarget.Pairing(hostId, relayAllowed = devicePrefs.prefs.value.allowsRelay))

/** Dials a computer by address alone, the way for a network where it cannot be found by name. */
internal fun FeatureWiring.startPairingByAddress(address: PeerAddress) = dial(ConnectTarget.Lan(address))

/** Dials the computer that refused the last session for being in use again, asking it to drop the other phone. */
internal fun FeatureWiring.takeOver(): ActiveSession? {
    val target = holder.lastTarget ?: return null
    if (storage.identityMissing) return null
    return gate.dial { holder.connect(target, takingOver = true) }
}

/** The only way to the session holder: the plan gate stands in front of every new connection. */
private fun FeatureWiring.dial(target: ConnectTarget): ActiveSession? {
    waiting.stop()
    return if (storage.identityMissing) null else gate.dial { holder.connect(target) }
}
