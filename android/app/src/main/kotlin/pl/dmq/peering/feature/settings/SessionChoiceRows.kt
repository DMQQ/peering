package pl.dmq.peering.feature.settings

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.ControlPicker
import pl.dmq.peering.ui.kit.ControlToggle
import pl.dmq.peering.ui.kit.ControlsDivider
import pl.dmq.peering.ui.kit.SessionIcons

/** Pointer speed, what typing does on its own, and the figures the status pill can show. */
@Composable
internal fun SessionChoiceRows(prefs: DevicePrefs, presenter: SettingsPresenter) {
    ControlPicker(
        title = stringResource(R.string.session_pointer_speed),
        icon = SessionIcons.speed,
        selected = prefs.pointerSpeed,
        options = POINTER_SPEEDS,
        optionTitle = { "${it.toString().removeSuffix(".0")}×" },
        onSelect = presenter::choosePointerSpeed,
    )
    ControlsDivider()
    ControlToggle(stringResource(R.string.session_open_keyboard_for_text), SessionIcons.keyboard, prefs.opensKeyboardForTextFields, presenter::setOpensKeyboardForTextFields)
    ControlsDivider()
    ControlToggle(stringResource(R.string.session_zoom_text_fields), AppIcons.fit, prefs.zoomsToTextFields, presenter::setZoomsToTextFields)
    ControlsDivider()
    ControlToggle(stringResource(R.string.session_suggested_actions), AppIcons.sparkles, prefs.suggestsActions, presenter::setSuggestsActions)
    ControlsDivider()
    ControlToggle(stringResource(R.string.settings_close_panels), SessionIcons.apps, prefs.hidesPanelAfterSelect, presenter::setHidesPanelAfterSelect)
    ControlsDivider()
    ControlToggle(stringResource(R.string.session_show_ping), SessionIcons.speed, prefs.showsPing, presenter::setShowsPing)
    ControlsDivider()
    ControlToggle(stringResource(R.string.session_show_video_stats), AppIcons.network, prefs.showsVideoStats, presenter::setShowsVideoStats)
}
