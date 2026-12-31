package pl.dmq.peering.ui.wiring

import android.view.Surface
import androidx.compose.runtime.MutableState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import pl.dmq.peering.feature.paywall.RelayAllowance
import pl.dmq.peering.feature.remote.ClipboardPort
import pl.dmq.peering.feature.remote.CommandSink
import pl.dmq.peering.feature.remote.HubCapabilities
import pl.dmq.peering.feature.remote.HubEntry
import pl.dmq.peering.feature.remote.MacroStore
import pl.dmq.peering.feature.remote.QualityPort
import pl.dmq.peering.feature.remote.RemoteModel
import pl.dmq.peering.session.clipboard.ClipboardContent
import pl.dmq.peering.session.screen.dock.ApplicationUsage
import pl.dmq.peering.feature.remote.StatusPillMemory
import pl.dmq.peering.feature.remote.RemoteUiState
import pl.dmq.peering.feature.remote.SurfaceListener
import pl.dmq.peering.feature.remote.relayMinutesLeft
import pl.dmq.peering.feature.settings.DevicePreferences
import pl.dmq.peering.session.controller.SessionController
import pl.dmq.peering.session.controller.changeHostSettings
import pl.dmq.peering.session.controller.refreshHostSettings
import pl.dmq.peering.session.controller.videoCounters
import pl.dmq.peering.session.screen.VideoCounters
import pl.dmq.peering.session.terminal.TerminalsState
import pl.dmq.peering.wire.HostSettings

/** The remote screen over the live session: its state, its input, and the picture's surface. */
@OptIn(ExperimentalCoroutinesApi::class)
internal class ControllerRemoteModel(
    private val controller: SessionController,
    override val hostId: String?,
    override val privacyMode: MutableState<Boolean>,
    private val picture: SurfacePicture,
    scope: CoroutineScope,
    override val quality: QualityPort,
    override val prefs: DevicePreferences,
    override val macros: MacroStore,
    override val applicationUsage: ApplicationUsage?,
    relayAllowance: StateFlow<RelayAllowance>,
    private val onDisconnect: () -> Unit,
    private val onLeave: () -> Unit,
    private val onOpenHub: () -> Unit,
    private val openModeChoice: () -> Unit,
    private val onOpenPaywall: () -> Unit,
) : RemoteModel {
    override val statusPillMemory = StatusPillMemory()

    private val terminals = controller.state.map { controller.terminals }.distinctUntilChanged()
        .flatMapLatest { it?.state ?: flowOf(TerminalsState()) }

    override val state: StateFlow<RemoteUiState> = combine(controller.state, picture.pixelSize, relayAllowance, terminals) { session, pixels, allowance, shells ->
        val running = shells.tabs.count { it.isRunning }
        remoteUiState(session, pixels, hubCapabilities(), relayMinutesLeft(allowance))
            .copy(runningTerminals = running, terminalAttention = shells.tabs.any { it.attention != null })
    }.stateIn(scope, SharingStarted.Eagerly, RemoteUiState.INITIAL)

    override val commands: CommandSink = CommandSink { controller.send(it) }

    // The hub is its own activity, so this screen's surface is destroyed while it is open and the stream restarts on return.
    override val surface: SurfaceListener = object : SurfaceListener by picture {
        override fun onSurfaceAvailable(surface: Surface) {
            picture.onSurfaceAvailable(surface)
            if (picture.surfaceReturnedWithoutKeyframe) controller.retryPicture()
        }
    }

    override val clipboard: ClipboardPort = object : ClipboardPort {
        override val history = controller.clipboardHistory.entries

        override fun conceal(content: ClipboardContent) = controller.clipboardHistory.conceal(content)

        override fun sendImage(png: ByteArray) = controller.sendClipboardImage(png)

        override fun remove(id: Long) = controller.clipboardHistory.remove(id)

        override fun clear() = controller.clipboardHistory.clear()
    }

    override fun onHubEntry(entry: HubEntry) {
        when (entry) {
            HubEntry.HUB -> onOpenHub()
            HubEntry.DISCONNECT -> onDisconnect()
        }
    }

    override val videoCounters: VideoCounters? get() = controller.videoCounters

    override fun changeHostSettings(patch: HostSettings) = controller.changeHostSettings(patch)

    override fun refreshHostSettings() {
        controller.refreshHostSettings()
    }

    override fun closeMosaic() = controller.closeMosaic()

    override fun onStepAway() = onLeave()

    override fun onChangeMode() = openModeChoice()

    override fun onRetryPicture() {
        controller.retryPicture()
    }

    override fun onRelayUpgradeRequested() = onOpenPaywall()

    private fun hubCapabilities(): HubCapabilities =
        HubCapabilities(
            agentChat = controller.agentChat != null,
            fileBrowser = controller.files != null,
            terminal = controller.terminals != null,
        )
}
