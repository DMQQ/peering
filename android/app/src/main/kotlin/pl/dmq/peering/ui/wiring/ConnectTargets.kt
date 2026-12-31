package pl.dmq.peering.ui.wiring

import pl.dmq.peering.session.controller.ConnectTarget
import pl.dmq.peering.session.controller.DialInputs
import pl.dmq.peering.session.controller.DialPlanner
import pl.dmq.peering.session.ports.PeerAddress

/**
 * A paired Mac is dialled on the local network when it is, or was, seen there, with the relay only behind that and only
 * when [relayAllowed]. [phone] decides which of the remembered addresses can be used: the hotspot one only when the phone
 * is sharing its connection, the Tailscale one only while the phone is on a tailnet.
 */
internal fun pairedTarget(
    hostId: String,
    discovered: PeerAddress?,
    remembered: PeerAddress?,
    relayAllowed: Boolean,
    phone: PhoneNetwork = PhoneNetwork.Unknown,
    rememberedTailnet: PeerAddress? = null,
    rememberedHotspot: PeerAddress? = null,
): ConnectTarget.Paired = ConnectTarget.Paired(
    hostId,
    discovered,
    remembered,
    relayAllowed = relayAllowed,
    hotspot = phone.hotspotAddress(rememberedHotspot ?: remembered),
    tailnet = rememberedTailnet.takeIf { phone.onTailnet },
    phoneOnLocalNetwork = phone.onLocalNetwork,
)

/** Whether a paired computer has nowhere to be dialled yet, so it can only be waited for. */
internal val ConnectTarget.Paired.hasNoRoute: Boolean
    get() = DialPlanner.plan(DialInputs(discovered, remembered, relayAllowed, hotspot = hotspot, tailnet = tailnet, phoneOnLocalNetwork = phoneOnLocalNetwork)).isEmpty()
