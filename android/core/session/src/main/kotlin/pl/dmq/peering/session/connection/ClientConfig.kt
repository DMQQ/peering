package pl.dmq.peering.session.connection

import kotlinx.serialization.json.JsonElement

/**
 * What this client knows before the handshake. [serverKey] is the host key from the TLS certificate the transport
 * received, never a value the host sent. [dialledHostId] is set when the user chose a host by its id. [resumeSource]
 * is the capture source to resume on a reconnect. [clientPlatform] and [videoCodecs] are omitted from the hello when
 * null. [readsWallpaper] and [acceptsFileOffers] are said only when true, and only a screen that shows them may say so.
 * [takesOver] asks a pinned computer to drop the phone using it.
 * [readsHostSettings] is true only on a link whose decoder knows that frame.
 */
class ClientConfig(
    val clientId: String,
    val clientName: String,
    val dialledHostId: String?,
    val serverKey: ByteArray,
    val resumeSource: JsonElement? = null,
    val clientPlatform: String? = null,
    val videoCodecs: List<String>? = null,
    val readsWallpaper: Boolean = false,
    val acceptsFileOffers: Boolean = false,
    val readsHostSettings: Boolean = false,
    val takesOver: Boolean = false,
    val supportsDirectCandidates: Boolean = false,
)
