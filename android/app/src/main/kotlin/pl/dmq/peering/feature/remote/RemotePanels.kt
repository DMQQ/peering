package pl.dmq.peering.feature.remote

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import pl.dmq.peering.feature.settings.DevicePrefs
import pl.dmq.peering.session.screen.pointer.PointerDriver

/** What the panels need that the screen already holds. */
internal class PanelContext(
    val model: RemoteModel,
    val state: RemoteUiState,
    val prefs: DevicePrefs,
    val screen: SessionScreenState,
    val actions: RemoteActions,
    val keyboard: KeyboardPresenter,
    val sources: SourcesPresenter,
    val driver: PointerDriver,
    val canvas: RemoteCanvasPresenter,
    val customMacros: List<Macro>,
    val overlay: SessionOverlayState,
)

/** The content of whichever panel is open. */
@Composable
internal fun RemotePanel(panel: SessionPanel, context: PanelContext) {
    val latches by context.keyboard.latches.collectAsState()
    val macros = remember(context.customMacros) { Macros.defaults + context.customMacros }
    when (panel) {
        SessionPanel.SHORTCUTS -> ShortcutsPanelContent(context, macros, latches)
        SessionPanel.CLIPBOARD -> ClipboardPanelContent(context)
        SessionPanel.SOURCES -> SourcesPanelContent(context)
        SessionPanel.TRACKPAD -> TrackpadPanel(context)
        SessionPanel.FILES -> LocalFilesPanel.current?.invoke { context.screen.closePanel() }
    }
}

@Composable
private fun ClipboardPanelContent(context: PanelContext) {
    val history by context.model.clipboard.history.collectAsState()
    ClipboardPanel(
        ClipboardActions(
            ready = context.state.hostName != null,
            host = context.state.hostClipboard,
            history = history,
            onRequestHost = context.actions::requestHostClipboard,
            onSend = context.actions::send,
            onPasteOnComputer = context.actions::paste,
            onConceal = context.model.clipboard::conceal,
            onSendImage = context.actions::sendImage,
            onRemoveEntry = context.model.clipboard::remove,
            onClearHistory = context.model.clipboard::clear,
        ),
    )
}

@Composable
private fun SourcesPanelContent(context: PanelContext) {
    SourcesPanel(
        catalog = context.state.catalog,
        chosen = context.state.chosenSource,
        presenter = context.sources,
        onPicked = { if (context.prefs.hidesPanelAfterSelect) context.screen.closePanel() },
        mosaic = MosaicPanel(context.state.mosaic, context.state.rememberedMosaic),
        features = context.state.sourcesFeatures,
    )
}
