package pl.dmq.peering.feature.remote

import androidx.compose.runtime.MutableState
import kotlinx.coroutines.flow.StateFlow
import pl.dmq.peering.session.screen.dock.ApplicationUsage
import pl.dmq.peering.feature.settings.DevicePreferences
import pl.dmq.peering.session.screen.VideoCounters
import pl.dmq.peering.wire.HostSettings

/** What the remote screen needs from the session. The session side implements it; the screen never talks to the wire. */
interface RemoteModel {
    val state: StateFlow<RemoteUiState>

    /** Where the user's input goes. */
    val commands: CommandSink

    /** Receives the picture's surface, for the decoder to draw into. */
    val surface: SurfaceListener

    /** The picture quality the Settings panel reads and changes. */
    val quality: QualityPort

    /** Whether the computer's displays are dimmed. It lives with the session, which the Settings tab also changes it through. */
    val privacyMode: MutableState<Boolean>

    /** Whether this session has already opened its status pill by itself. */
    val statusPillMemory: StatusPillMemory

    /** The choices Settings keeps: interaction, fit or fill, keyboard mode, closing panels, device name. */
    val prefs: DevicePreferences

    /** The clipboard history and the pictures the Clipboard panel moves. */
    val clipboard: ClipboardPort

    /** The shortcuts the user added. */
    val macros: MacroStore

    /** How often each of this computer's apps was opened from here, or null when the session has no host id to keep it under. */
    val applicationUsage: ApplicationUsage? get() = null

    /** The paired computer's id, which its wallpaper is kept under, or null when the session has none. */
    val hostId: String? get() = null

    /** What the picture has delivered on this link, or null between links. */
    val videoCounters: VideoCounters? get() = null

    fun changeHostSettings(patch: HostSettings)

    /** Asks the computer to report its settings again. */
    fun refreshHostSettings()

    /** Leaves the mosaic for the computer's first display and forgets the arrangement. */
    fun closeMosaic()

    /** A hub entry the remote screen does not open itself: Agents, Files, Terminal or Disconnect. */
    fun onHubEntry(entry: HubEntry)

    /** Leaves the session screen and keeps the session running, as the Connect chip does. */
    fun onStepAway()

    /** Opens the choice between the screen, the workspace and the remote dock. */
    fun onChangeMode()

    /** The picture stalled or failed and the user asked for it again. */
    fun onRetryPicture()

    /** A quality the session cannot stream without more relay time was picked: the paywall opens. */
    fun onRelayUpgradeRequested()
}
