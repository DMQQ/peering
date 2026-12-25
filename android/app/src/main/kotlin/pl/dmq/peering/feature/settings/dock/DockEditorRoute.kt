package pl.dmq.peering.feature.settings.dock

import androidx.activity.compose.BackHandler
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import pl.dmq.peering.session.screen.dock.DockLayout
import pl.dmq.peering.session.screen.dock.DockLayoutStore

/** The Dock screen and its app picker. [apps] is what the computer [hostId] lists now, empty without a connection to it. */
@Composable
fun DockEditorRoute(store: DockLayoutStore, hostId: String?, apps: List<DockLayout.PinnedApp>, onBack: () -> Unit) {
    val layout by store.layout.collectAsState()
    var choosing by rememberSaveable { mutableStateOf(false) }
    BackHandler(enabled = choosing) { choosing = false }
    if (choosing && hostId != null) {
        DockAppPickerScreen(apps, layout.pins(hostId), onToggle = { app -> store.change { it.togglingPin(app, hostId) } }, onBack = { choosing = false })
    } else {
        DockEditorScreen(layout, hostId, onChange = store::change, onChooseApps = { choosing = true }, onBack = onBack)
    }
}
