package pl.dmq.peering.feature.remote

import androidx.compose.ui.graphics.ImageBitmap
import pl.dmq.peering.session.screen.HostSettingsForm
import pl.dmq.peering.session.screen.VideoRate

/** What the top bar shows about the session: the facts, then the state of the toggles its card flips. */
data class StatusUi(
    val overlay: SessionOverlayState,
    val sourceTitle: String?,
    /** The number of tiles while a mosaic is on screen, else null. */
    val mosaicWindows: Int?,
    val darkened: Boolean,
    /** Whether the host can lock and darken; one that cannot gets neither control. */
    val screenControls: Boolean,
    val zoomPercent: Int?,
    val terminalOffered: Boolean,
    val runningTerminals: Int,
    val terminalAttention: Boolean,
    val canReturnToMosaic: Boolean,
    val soundOn: Boolean,
    val showsPing: Boolean,
    val showsVideoStats: Boolean,
    val host: HostSettingsForm,
    val rate: VideoRate,
    val wallpaper: ImageBitmap?,
)

/** What a tap on the top bar and its card does. */
class StatusActions(
    val onLock: () -> Unit,
    val onToggleDark: () -> Unit,
    val onSleep: () -> Unit,
    val onScreenshot: () -> Unit,
    val onResetZoom: () -> Unit,
    val onImmersive: () -> Unit,
    val onStepAway: () -> Unit,
    val onOpenTerminal: () -> Unit,
    val onChangeMode: () -> Unit,
    val onDisconnect: () -> Unit,
    val onBackToMosaic: () -> Unit,
    val onCloseMosaic: () -> Unit,
    val onToggleSound: () -> Unit,
    val onScreenScale: (Int) -> Unit,
    val onHoldingScreenScale: (Boolean) -> Unit,
    val onSearch: () -> Unit,
)
