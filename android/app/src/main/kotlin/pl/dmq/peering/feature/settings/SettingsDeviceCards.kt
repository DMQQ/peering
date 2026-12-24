package pl.dmq.peering.feature.settings

import java.text.NumberFormat
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.DarkMode
import androidx.compose.material.icons.outlined.MonitorHeart
import androidx.compose.material.icons.outlined.PanTool
import androidx.compose.material.icons.outlined.Speed
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.ControlPicker
import pl.dmq.peering.ui.kit.ControlRow
import pl.dmq.peering.ui.kit.ControlToggle
import pl.dmq.peering.ui.kit.ControlsCard
import pl.dmq.peering.ui.kit.ControlsDivider
import pl.dmq.peering.ui.kit.ControlLink
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

@Composable
internal fun DeviceCard(name: String, onRename: (String) -> Unit) {
    ControlsCard(stringResource(R.string.settings_device_heading), footer = stringResource(R.string.settings_device_footer)) {
        ControlRow(stringResource(R.string.settings_device_name), SessionIcons.phone) { DeviceNameField(name, onRename) }
    }
}

@Composable
private fun DeviceNameField(name: String, onRename: (String) -> Unit) {
    var draft by remember(name) { mutableStateOf(name) }
    BasicTextField(
        value = draft,
        onValueChange = { draft = it },
        singleLine = true,
        textStyle = PeeringText.subheadline.copy(color = PeeringColors.muted, textAlign = TextAlign.End),
        cursorBrush = SolidColor(PeeringColors.accent),
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Done),
        keyboardActions = KeyboardActions(onDone = { onRename(draft) }),
        modifier = Modifier.widthIn(min = 96.dp, max = 200.dp).onFocusChanged { if (!it.isFocused) onRename(draft) },
    )
}

@Composable
internal fun SessionControlsCard(prefs: DevicePrefs, presenter: SettingsPresenter) {
    ControlsCard(stringResource(R.string.settings_controls_heading)) {
        ControlToggle(
            stringResource(R.string.settings_ask_how_to_use),
            SessionIcons.apps,
            prefs.asksHowToUse,
            presenter::setAsksHowToUse,
        )
        ControlsDivider()
        ControlPicker(
            title = stringResource(R.string.settings_pointer_speed),
            icon = Icons.Outlined.Speed,
            selected = prefs.pointerSpeed,
            options = POINTER_SPEEDS,
            optionTitle = { speedText(it) },
            onSelect = presenter::setPointerSpeed,
        )
        ControlsDivider()
        ControlToggle(
            stringResource(R.string.panel_open_for_text_fields),
            SessionIcons.keyboard,
            prefs.opensKeyboardForTextFields,
            presenter::setOpensKeyboardForTextFields,
        )
        ControlsDivider()
        ControlToggle(
            stringResource(R.string.panel_zoom_to_text_fields),
            AppIcons.fit,
            prefs.zoomsToTextFields,
            presenter::setZoomsToTextFields,
        )
        ControlsDivider()
        ControlToggle(stringResource(R.string.settings_suggested_actions), AppIcons.sparkles, prefs.suggestsActions, presenter::setSuggestsActions)
        ControlsDivider()
        ControlToggle(
            stringResource(R.string.settings_close_panels),
            SessionIcons.apps,
            prefs.hidesPanelAfterSelect,
            presenter::setHidesPanelAfterSelect,
        )
        ControlsDivider()
        ControlToggle(stringResource(R.string.settings_show_ping), AppIcons.timer, prefs.showsPing, presenter::setShowsPing)
        ControlsDivider()
        ControlToggle(stringResource(R.string.settings_video_stats), Icons.Outlined.MonitorHeart, prefs.showsVideoStats, presenter::setShowsVideoStats)
    }
}

@Composable
internal fun BackgroundCard(
    prefs: DevicePrefs,
    presenter: SettingsPresenter,
    onNotificationsTurnedOn: () -> Unit,
    onDecisionsOnly: (Boolean) -> Unit,
) {
    ControlsCard(stringResource(R.string.settings_background_heading), footer = stringResource(R.string.settings_background_footer)) {
        ControlToggle(
            stringResource(R.string.settings_background_sessions),
            AppIcons.reconnect,
            prefs.keepsSessionInBackground,
            presenter::setKeepsSessionInBackground,
        )
        ControlsDivider()
        ControlToggle(stringResource(R.string.settings_decisions_only), Icons.Outlined.PanTool, prefs.notifiesDecisionsOnly, onDecisionsOnly)
        ControlsDivider()
        ControlToggle(
            stringResource(R.string.settings_notifications),
            AppIcons.notification,
            prefs.notifies,
            onCheckedChange = { on ->
                presenter.setNotifies(on)
                if (on) onNotificationsTurnedOn()
            },
        )
    }
}

@Composable
internal fun RemoteAccessCard(state: SettingsUiState, privacy: PrivacyMode?, onAllowRelay: (Boolean) -> Unit, onSeePlans: () -> Unit) {
    val footer = if (privacy != null) R.string.settings_remote_footer_connected else R.string.settings_remote_footer
    ControlsCard(stringResource(R.string.settings_remote_heading), footer = stringResource(footer)) {
        ControlToggle(stringResource(R.string.settings_allow_relay), AppIcons.network, state.prefs.allowsRelay, onAllowRelay)
        if (privacy != null) {
            ControlsDivider()
            ControlToggle(stringResource(R.string.settings_privacy_mode), Icons.Outlined.DarkMode, privacy.enabled, privacy.onChange)
        }
        if (!state.relayUnlimited) {
            ControlsDivider()
            ControlLink(stringResource(R.string.settings_upgrade), AppIcons.sparkles, onSeePlans)
        }
    }
}

private val POINTER_SPEEDS = listOf(1.0, 1.5, 2.0, 2.5, 3.0)

private fun speedText(speed: Double): String = NumberFormat.getNumberInstance().format(speed) + "\u00D7"
