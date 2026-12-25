package pl.dmq.peering.session.controller

import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext
import pl.dmq.peering.session.clipboard.ClipboardHistory
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.ports.DeviceIdentity
import pl.dmq.peering.session.path.PhoneAddresses
import pl.dmq.peering.session.ports.Discovery
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.ports.PinStore
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.ports.Random
import pl.dmq.peering.session.ports.SessionLog
import pl.dmq.peering.session.ports.VideoSink
import pl.dmq.peering.session.screen.PhoneStreamChoices

/**
 * Everything a [SessionController] reaches outside itself. [relay] is needed only for relay targets, and [discovery] only
 * for pairing, since a QR code names a host but not where it is. [videoCodecs] are the codecs this device decodes, best first; null
 * declares none, which the host reads as both. [lanReached] hears the address of each host a session
 * opened to on the local network, so the next dial can start there before discovery has answered; [tailnetReached] hears the Tailscale address of each host a session opened to. [hostAnnounced] hears the `host:port` addresses a host announces for its networks. [readsWallpaper] is true only where a screen draws the host's wallpaper, and [wallpaperReceived] hears each one. [currentTarget] is read at every dial, so a reconnect after the phone changed networks uses the addresses and network the phone has now, not the ones the session began with.
 * [clipboardHistory] outlives a session when the owner passes the same one to each. [readerContext] is where the control
 * stream is cut into frames, so a large frame is not copied on the thread that draws.
 * [phoneAddresses] lists the phone's own interfaces, which a relayed QUIC session offers the computer a direct path to.
 * [soundWanted] is false while the computer's sound would be dropped.
 * [streamChoices] is how this phone asks every computer to stream to it.
 * [acceptsFileOffers] is true only where a screen shows the files the computer offers.
 * [agentStore] keeps the spending caps and limit warnings of agent chats; [agentDecisionsOnly] is the alert preference.
 */
class SessionPorts(
    val identity: DeviceIdentity,
    val clientName: String,
    val pins: PinStore,
    val random: Random,
    val clock: Clock,
    val control: ControlConnector,
    val discovery: Discovery,
    val sink: VideoSink,
    val downloads: DownloadWriter,
    val relay: RelayPorts? = null,
    val quality: QualitySource = QualitySource.Default,
    val videoCodecs: List<String>? = null,
    val log: SessionLog = SessionLog.None,
    val timing: SessionLog = SessionLog.None,
    val lanReached: (hostId: String, address: PeerAddress) -> Unit = { _, _ -> },
    val clipboardHistory: ClipboardHistory = ClipboardHistory(),
    val readerContext: CoroutineContext = EmptyCoroutineContext,
    val acceptsFileOffers: Boolean = false,
    val tailnetReached: (hostId: String, address: PeerAddress) -> Unit = { _, _ -> },
    val currentTarget: (given: ConnectTarget) -> ConnectTarget = { it },
    val hostAnnounced: (hostId: String, addresses: List<String>) -> Unit = { _, _ -> },
    val readsWallpaper: Boolean = false,
    val wallpaperReceived: (hostId: String, jpeg: ByteArray) -> Unit = { _, _ -> },
    val streamChoices: PhoneStreamChoices = PhoneStreamChoices.unstored(),
    val soundWanted: () -> Boolean = { true },
    val agentStore: KeyValueStore? = null,
    val agentDecisionsOnly: () -> Boolean = { false },
    val phoneAddresses: suspend () -> PhoneAddresses = { PhoneAddresses() },
)
