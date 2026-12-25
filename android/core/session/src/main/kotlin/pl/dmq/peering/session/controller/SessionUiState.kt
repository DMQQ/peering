package pl.dmq.peering.session.controller

import pl.dmq.peering.session.clipboard.ClipboardContent
import pl.dmq.peering.wire.CaptureCatalog
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.FileOffer
import pl.dmq.peering.wire.FrontmostApp
import pl.dmq.peering.wire.HostSettings
import pl.dmq.peering.wire.MosaicLayout
import pl.dmq.peering.wire.NoticePayload
import pl.dmq.peering.session.path.PathKind
import pl.dmq.peering.session.recovery.LinkRecoveryIndicator
import pl.dmq.peering.session.relay.DirectPathState
import pl.dmq.peering.wire.QualityTier
import pl.dmq.peering.wire.VideoStreamConfig

/** Everything the session screen shows. Changes are published as one value, so a screen never sees half an update. */
data class SessionUiState(
    val phase: SessionPhase = SessionPhase.Idle,
    val catalogue: CaptureCatalog? = null,
    val activeSource: CaptureSource? = null,
    /** The last mosaic asked for in this session, which the panel offers a way back to. */
    val rememberedMosaic: MosaicLayout? = null,
    val latencyMillis: Int? = null,
    val picture: PictureState = PictureState.Connecting,
    val notice: String? = null,
    /** The same notice with the code and display ids the host sent with it, or null when none stands. */
    val hostNotice: NoticePayload? = null,
    /** The display a password prompt is open on that the picture does not show; the screen offers the whole display. Null when none stands. */
    val passwordPromptDisplayId: Long? = null,
    /** The prompt's own words as the Mac's dialog puts them, so the person can see what the password approves. Null when the host sent none. */
    val passwordPromptText: String? = null,
    /** What the computer's clipboard held when last asked, or null before it answered. */
    val hostClipboard: ClipboardContent? = null,
    /** The computer's own report of its pointer, or null before one arrived. */
    val hostPointer: HostPointer? = null,
    /** The computer's focus: a text field or not. Null before it said. */
    val hostTextFocus: HostTextFocus? = null,
    /** What the focused field holds, or null before the computer said or after the focus moved. */
    val hostField: HostField? = null,
    val qualityCeiling: QualityTier = QualityTier.HIGH,
    /** How the attempt at a direct path stands, or null when this link makes none (a session on the local network). */
    val directPath: DirectPathState? = null,
    /** Where a QUIC session through the relay went since; null until it moved. */
    val movedPath: PathKind? = null,
    /** What the reconnect card says, or null while the link is healthy. Held up from the first stall until the host answers and a picture is back. */
    val recovery: LinkRecoveryIndicator.Stage? = null,
    /** While reconnecting between attempts, when the next one starts, in the session clock's monotonic seconds; null otherwise. */
    val nextAttemptAtSeconds: Double? = null,
    /** Why the last reconnect attempt failed, or null when the link was lost without one or the session is healthy. */
    val lastFailure: SessionFailure? = null,
    /** Whether a control connection is open and the handshake runs on it: the "securing" step of a reconnect. */
    val handshaking: Boolean = false,
    /** Files the computer offered the phone and the person has not answered; empty unless the ports accept offers. */
    val fileOffers: List<FileOffer> = emptyList(),
    /** The host's app, build and system versions from its hello, for support logs; null before the hello or for a host that sends none. */
    val hostVersions: HostVersions? = null,
    /** The application in front on the computer, or null before it said. */
    val frontmostApp: FrontmostApp? = null,
    /** The computer app's settings, or null before it reported any, as a host that reports none. */
    val hostSettings: HostSettings? = null,
    /** The codec and size of the stream last configured, or null before the computer sent one. */
    val videoStream: VideoStreamConfig? = null,
)
