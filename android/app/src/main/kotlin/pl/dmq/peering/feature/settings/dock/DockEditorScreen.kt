package pl.dmq.peering.feature.settings.dock

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.dock.DockLayout
import pl.dmq.peering.session.screen.dock.moved
import pl.dmq.peering.ui.kit.ControlLink
import pl.dmq.peering.ui.kit.ControlToggle
import pl.dmq.peering.ui.kit.ControlsCard
import pl.dmq.peering.ui.kit.ControlsDivider
import pl.dmq.peering.ui.kit.PeeringAlert
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.TitleBarScreen
import pl.dmq.peering.ui.kit.cardBackground
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringBackdrop

/** What the dock holds, in what order, and what is left out. [hostId] is the computer whose pinned apps are edited. */
@Composable
internal fun DockEditorScreen(
    layout: DockLayout,
    hostId: String?,
    onChange: ((DockLayout) -> DockLayout) -> Unit,
    onChooseApps: () -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var addsShortcut by rememberSaveable { mutableStateOf(false) }
    var asksToReset by rememberSaveable { mutableStateOf(false) }
    TitleBarScreen(stringResource(R.string.dock_editor_title), modifier.peeringBackdrop(), onBack = onBack) {
        DockButtonsCard(layout, onChange) { addsShortcut = true }
        DockAppsCard(layout, hostId, onChange, onChooseApps)
        Text(
            stringResource(R.string.dock_editor_reset),
            style = PeeringText.subheadlineMedium,
            color = PeeringColors.danger,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(bottom = 36.dp).fillMaxWidth().cardBackground()
                .tappable({ asksToReset = true }).padding(16.dp),
        )
    }
    if (asksToReset) {
        PeeringAlert(
            title = stringResource(R.string.dock_editor_reset_title),
            message = stringResource(R.string.dock_editor_reset_text),
            confirm = stringResource(R.string.dock_editor_reset_confirm),
            onConfirm = {
                asksToReset = false
                onChange { DockLayout() }
            },
            cancel = stringResource(R.string.settings_cancel),
            onCancel = { asksToReset = false },
            destructive = true,
        )
    }
    if (addsShortcut) {
        ShortcutSheet(
            onDismiss = { addsShortcut = false },
            onAdd = { label, keyCode, modifiers ->
                onChange { it.adding(label, keyCode, modifiers).first }
                addsShortcut = false
            },
        )
    }
}

@Composable
private fun DockAppsCard(layout: DockLayout, hostId: String?, onChange: ((DockLayout) -> DockLayout) -> Unit, onChooseApps: () -> Unit) {
    ControlsCard(stringResource(R.string.dock_editor_apps_heading), footer = stringResource(R.string.dock_editor_apps_footer)) {
        ControlToggle(
            stringResource(R.string.dock_editor_app_actions),
            SessionIcons.apps,
            layout.showsAppActions,
            { shows -> onChange { it.copy(showsAppActions = shows) } },
        )
        if (hostId == null) return@ControlsCard
        ControlsDivider()
        val pins = layout.pins(hostId)
        ReorderColumn(pins, id = { it.bundleIdentifier }, onMove = { from, to -> onChange { it.withPins(pins.moved(from, to), hostId) } }) { app ->
            DockRow(app.title, icon = null) {
                DeleteButton(app.title) { onChange { it.withPins(pins - app, hostId) } }
            }
        }
        ControlLink(stringResource(R.string.dock_editor_choose_apps), SessionIcons.apps, onChooseApps)
    }
}
