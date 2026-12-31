package pl.dmq.peering.wire

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonElement

/** Byte fields travel as padded base64 text; the `...Bytes` accessors decode them on demand. */
@Serializable
data class ClientHello(
    val clientID: String,
    val clientName: String,
    val protocolVersion: Int,
    val wantsPairing: Boolean,
    val lostPairing: Boolean? = null,
    /** Set when the person chose to displace the phone using this computer. Honoured only for a phone whose key it has pinned. */
    val takesOver: Boolean? = null,
    val resumeSource: JsonElement? = null,
    val clientPlatform: String? = null,
    /** Codec names this phone decodes, best first. Absent means the phone decodes both. */
    val videoCodecs: List<String>? = null,
    /** Whether this phone reads [MessageKind.Wallpaper]. Absent means no: an older build fails on a kind it does not know. */
    val readsWallpaper: Boolean? = null,
    /** Whether this phone reads [MessageKind.FileOffer]. Absent means no. */
    val acceptsFileOffers: Boolean? = null,
    /** Whether this phone reads [MessageKind.HostSettings]. Absent means no. */
    val readsHostSettings: Boolean? = null,
    /** Whether this phone probes the addresses a host announces, so a Mac adds its router's forwarded port. Absent means no. */
    val supportsDirectCandidates: Boolean? = null,
    /** Whether this phone reads [MessageKind.FrontmostApp]. Absent means no. */
    val supportsFrontmostApp: Boolean? = null,
    /** Whether this phone decodes [AgentStreamPayload.Thinking]. Absent means no: an unknown case fails the whole message. */
    val readsAgentThinking: Boolean? = null,
    /** Whether this phone steps over a frame kind, a message case or an enum value it has no name for and keeps the session. Absent means no. */
    val skipsUnknownMessages: Boolean? = null,
) {
    companion object {
        /** The host skips pairing for a pinned key unless the phone says it lost the pin for this Mac. */
        fun hostTreatsAsPaired(pinned: Boolean, lostPairing: Boolean?): Boolean = pinned && lostPairing != true
    }
}

@Serializable
data class ServerHello(
    val serverID: String,
    val hostName: String,
    val protocolVersion: Int,
    val alreadyPaired: Boolean,
    val macAddresses: List<String>? = null,
    val pushesTerminalAlertsWhileConnected: Boolean? = null,
    val agentChatAgents: List<String>? = null,
    val hostPlatform: String? = null,
    /** Whether the host reads pointer movement from a direct datagram. Absent means no. */
    val supportsDirectInput: Boolean? = null,
    /** Whether the host answers a phone that asked for streams with streams. Absent means no. */
    val supportsStreams: Boolean? = null,
    /** Whether the host answers [MessageKind.PathPing] on a QUIC session. Absent means no: an older host cannot read the kind. */
    val answersPathPings: Boolean? = null,
    /** Whether the host reads the phone's own [MessageKind.DirectCandidates] on a QUIC session. Absent means no. */
    val acceptsClientCandidates: Boolean? = null,
    /** Whether the host reads [QuitApplication]. Absent means no: an older host cannot decode it. */
    val quitsApplications: Boolean? = null,
    /** Whether the host adds, removes and renames virtual displays. Absent means no. */
    val supportsVirtualDisplayManagement: Boolean? = null,
    /** Whether the host reads [RaiseApplication]. Absent means no: an older host cannot decode it. */
    val raisesApplications: Boolean? = null,
    /** Whether the host answers [TerminalRequest.SearchFiles]. Absent means no. */
    val searchesFiles: Boolean? = null,
    /** Whether the host reads [SetHostSettings]. Absent means no: an older host cannot decode it. */
    val acceptsHostSettings: Boolean? = null,
    /** The host app's short version, so a report says which build was on the other end. Absent from an older host. */
    val hostAppVersion: String? = null,
    /** The host app's build number. Absent as [hostAppVersion]. */
    val hostAppBuild: String? = null,
    /** The host's operating system version. Absent as [hostAppVersion]. */
    val hostSystemVersion: String? = null,
    /**
     * Whether the host steps over a frame kind, a message case or an enum value it has no name for and keeps the session.
     * Absent means no: such a host ends the session on one, so a new command or kind goes to it only behind a capability flag.
     */
    val skipsUnknownMessages: Boolean? = null,
    /** Whether the host unpairs a phone that sends [MessageKind.Unpair]. Absent means no: an older host does not know the kind. */
    val unpairsOnRequest: Boolean? = null,
    /** The computer's product name (`MacBook Pro (14-inch, 2023)`), or its model identifier where it has none. The phone draws the host as it. Absent as [hostAppVersion]. */
    val hostModel: String? = null,
)

@Serializable
data class PairingCommit(val commitment: String) {
    val commitmentBytes: ByteArray get() = commitment.fromBase64()
}

@Serializable
data class PairingReveal(val ephemeralPublicKey: String, val nonce: String) {
    val ephemeralPublicKeyBytes: ByteArray get() = ephemeralPublicKey.fromBase64()
    val nonceBytes: ByteArray get() = nonce.fromBase64()
}

/** [proof] is absent when the pairing digits were typed rather than scanned. */
@Serializable
data class PairConfirm(val accepted: Boolean, val proof: String? = null) {
    val proofBytes: ByteArray? get() = proof?.fromBase64()
}

/** [reason] is present when [accepted] is false. */
@Serializable
data class PairResult(val accepted: Boolean, val reason: String? = null)

/** A standing condition on the host. A null [message] clears it. */
@Serializable
data class NoticePayload(
    val message: String? = null,
    val symbol: String? = null,
    val lockedDisplayID: Long? = null,
    /** A stable name for the condition, so a phone can act on it without reading the sentence. Absent from an older host. */
    val code: String? = null,
    /** Set with a system prompt the picture does not show: the display it is on. */
    val promptDisplayID: Long? = null,
    /** Set with a system prompt the picture does not show: its words as the Mac's dialog puts them, so the phone can say what the password approves. */
    val promptText: String? = null,
) {
    /** Null for a payload with no code, and for a code a newer host invented. */
    val knownCode: NoticeCode? get() = NoticeCode.of(code)
}

/** What the host's clipboard holds. An older host sends only [text], with no [kind]: absent means text. [image] is padded base64 PNG. */
@Serializable
data class ClipboardPayload(
    val kind: String? = null,
    val text: String? = null,
    val image: String? = null,
    /** Absent unless true. */
    val concealed: Boolean? = null,
) {
    /** The app it was copied from marked it as secret, as password managers do: it may be pasted, never shown or kept. */
    val isConcealed: Boolean get() = concealed ?: false

    /** False for a kind a newer host invented: such a clipboard is ignored, never read as text. */
    val hasKnownKind: Boolean get() = kind == null || kind == "text" || kind == "image"

    /** The text, or null when the clipboard holds something else, such as an image. */
    val plainText: String? get() = if (kind == null || kind == "text") text else null

    /** The PNG, or null when the payload is not an image, is empty, is over [MAX_CLIPBOARD_IMAGE_BYTES] or is not base64. */
    val pngBytes: ByteArray?
        get() {
            if (kind != "image" || image.isNullOrEmpty()) return null
            val bytes = try {
                image.fromBase64()
            } catch (error: IllegalArgumentException) {
                return null
            }
            return bytes.takeIf { it.isNotEmpty() && it.size <= MAX_CLIPBOARD_IMAGE_BYTES }
        }
}

/** The largest picture either end carries, as the host's own limit. */
const val MAX_CLIPBOARD_IMAGE_BYTES = 8 * 1024 * 1024

/** Above [MAX_CLIPBOARD_IMAGE_BYTES] because the host guards the base64 form. */
const val MAX_CLIPBOARD_REASSEMBLED_BYTES = 12 * 1024 * 1024

/** Whether the phone is out of the foreground, so the host can stop encoding for a phone the OS has frozen. */
@Serializable
data class ClientStatePayload(val background: Boolean)

/** A pong is matched to its ping by [sequence]. */
@Serializable
data class PingPayload(val sequence: Long)

@Serializable
data class ErrorPayload(val code: String, val message: String) {
    companion object {
        /** The user pressed Stop on the host. The client must not reconnect. */
        const val HOST_STOPPED_CODE = "hostStopped"

        /** Another phone is using this computer; the newcomer may offer to take over. */
        const val ANOTHER_DEVICE_CODE = "anotherDevice"
    }
}

@Serializable
data class VideoKeyGrant(val secret: String) {
    val secretBytes: ByteArray get() = secret.fromBase64()
}

@Serializable
enum class VideoTransportKind {
    @SerialName("primary") PRIMARY,
    @SerialName("control") CONTROL,
}

@Serializable
data class VideoTransportRequest(val transport: VideoTransportKind, val reason: String)
