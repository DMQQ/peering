package pl.dmq.peering.feature.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.HostSettingsForm
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.ControlPicker
import pl.dmq.peering.ui.kit.ControlRow
import pl.dmq.peering.ui.kit.ControlsCard
import pl.dmq.peering.ui.kit.ControlsDivider
import pl.dmq.peering.ui.kit.PeeringSwitch
import pl.dmq.peering.ui.kit.ScreenScaleSlider
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.wire.HostSettings

/** The computer app's settings: this phone's stream choices, then the computer's own power settings. */
@Composable
internal fun ComputerHostCard(form: HostSettingsForm, change: (HostSettings) -> Unit) {
    val footer = if (form.canChange) R.string.session_host_footer_connected else R.string.session_host_footer_disconnected
    ControlsCard(stringResource(R.string.session_host_heading), footer = stringResource(footer)) {
        StreamRows(form, change)
        ControlsDivider()
        Column(Modifier.alpha(if (form.canChange) 1f else 0.5f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            PowerRows(form, change)
        }
    }
}

@Composable
private fun StreamRows(form: HostSettingsForm, change: (HostSettings) -> Unit) {
    ControlPicker(
        title = stringResource(R.string.session_frame_rate),
        icon = SessionIcons.speed,
        selected = form.frameRate,
        options = listOf(30, 60),
        optionTitle = { "$it fps" },
        onSelect = { change(HostSettings(captureFrameRate = it)) },
    )
    ControlsDivider()
    ControlPicker(
        title = stringResource(R.string.session_video_codec),
        icon = SessionIcons.fill,
        selected = form.codec,
        options = listOf("hevc", "h264"),
        optionTitle = { if (it == "hevc") "HEVC" else "H.264" },
        onSelect = { change(HostSettings(captureCodec = it)) },
    )
    ControlsDivider()
    ControlRow(stringResource(R.string.session_screen_size), AppIcons.computer) {
        val value = if (form.screenScale == 0) stringResource(R.string.session_screen_size_normal) else "+${form.screenScale}"
        Text(value, style = PeeringText.subheadline, color = PeeringColors.muted)
    }
    ScreenScaleSlider(
        steps = form.screenScaleSteps,
        current = form.screenScale,
        label = stringResource(R.string.session_screen_size),
        onCommit = { change(HostSettings(screenScale = it)) },
    )
}

@Composable
private fun PowerRows(form: HostSettingsForm, change: (HostSettings) -> Unit) {
    PowerSwitch(R.string.session_keep_awake, form.keepsAwake, form.canChange) { change(HostSettings(keepMacAwake = it)) }
    ControlsDivider()
    PowerSwitch(R.string.session_keep_awake_battery, form.keepsAwakeOnBattery, form.canChange) { change(HostSettings(keepAwakeOnBattery = it)) }
    ControlsDivider()
    PowerSwitch(R.string.session_keep_awake_schedule, form.scheduled, form.canChange) { change(HostSettings(keepAwakeScheduleEnabled = it)) }
    if (form.scheduled) {
        ControlsDivider()
        HourPicker(R.string.session_schedule_from, form.scheduleStartHour, form.canChange) { change(HostSettings(keepAwakeStartHour = it)) }
        ControlsDivider()
        HourPicker(R.string.session_schedule_until, form.scheduleEndHour, form.canChange) { change(HostSettings(keepAwakeEndHour = it)) }
    }
    ControlsDivider()
    PowerSwitch(R.string.session_lid_closed, form.runsWithLidClosed, form.lidSwitchEnabled) { change(HostSettings(keepRunningWithLidClosed = it)) }
    if (form.showsLidNote) Text(stringResource(R.string.session_lid_note), style = PeeringText.caption, color = PeeringColors.muted)
    ControlsDivider()
    ControlRow(stringResource(R.string.session_daily_wake), AppIcons.notification) {
        val value = form.wakeHour?.let(::hourText) ?: stringResource(R.string.session_daily_wake_off)
        Text(value, style = PeeringText.subheadline, color = PeeringColors.muted)
    }
}

@Composable
private fun PowerSwitch(title: Int, checked: Boolean, enabled: Boolean, onChange: (Boolean) -> Unit) {
    ControlRow(stringResource(title), AppIcons.power) { PeeringSwitch(checked, onChange, enabled = enabled) }
}

@Composable
private fun HourPicker(title: Int, hour: Int, enabled: Boolean, onSelect: (Int) -> Unit) {
    ControlPicker(
        title = stringResource(title),
        icon = AppIcons.power,
        selected = hour,
        options = (0..23).toList(),
        optionTitle = { hourText(it) },
        onSelect = { if (enabled) onSelect(it) },
    )
}

private fun hourText(hour: Int): String = "%02d:00".format(hour)
