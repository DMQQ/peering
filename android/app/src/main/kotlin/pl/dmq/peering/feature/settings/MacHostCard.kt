package pl.dmq.peering.feature.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Alarm
import androidx.compose.material.icons.outlined.BatteryFull
import androidx.compose.material.icons.outlined.Bedtime
import androidx.compose.material.icons.outlined.FormatSize
import androidx.compose.material.icons.outlined.LaptopMac
import androidx.compose.material.icons.outlined.Movie
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material.icons.outlined.Speed
import androidx.compose.material.icons.outlined.WbSunny
import androidx.compose.material.icons.outlined.WbTwilight
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import java.util.Locale
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.HostSettingsForm
import pl.dmq.peering.ui.kit.ControlPicker
import pl.dmq.peering.ui.kit.ControlRow
import pl.dmq.peering.ui.kit.ControlsCard
import pl.dmq.peering.ui.kit.ControlsDivider
import pl.dmq.peering.ui.kit.PeeringSwitch
import pl.dmq.peering.ui.kit.ScreenScaleSlider
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.wire.HostSettings

/** The computer's own settings, changed from here (SettingsTab+MacHost.swift). */
@Composable
internal fun MacHostCard(form: HostSettingsForm, change: (HostSettings) -> Unit) {
    val footer = if (form.canChange) R.string.mac_host_footer_connected else R.string.mac_host_footer_offline
    ControlsCard(stringResource(R.string.mac_host_heading), footer = stringResource(footer)) {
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
        title = stringResource(R.string.mac_host_frame_rate),
        icon = Icons.Outlined.Speed,
        selected = form.frameRate,
        options = listOf(30, 60),
        optionTitle = { "$it fps" },
        onSelect = { change(HostSettings(captureFrameRate = it)) },
    )
    ControlsDivider()
    ControlPicker(
        title = stringResource(R.string.mac_host_codec),
        icon = Icons.Outlined.Movie,
        selected = form.codec,
        options = listOf("hevc", "h264"),
        optionTitle = { if (it == "h264") "H.264" else "HEVC" },
        onSelect = { change(HostSettings(captureCodec = it)) },
    )
    ControlsDivider()
    ControlRow(stringResource(R.string.mac_host_screen_size), Icons.Outlined.FormatSize) {
        Value(if (form.screenScale == 0) stringResource(R.string.mac_host_normal) else "+${form.screenScale}")
    }
    ScreenScaleSlider(
        steps = form.screenScaleSteps,
        current = form.screenScale,
        label = stringResource(R.string.mac_host_screen_size),
        onCommit = { change(HostSettings(screenScale = it)) },
    )
}

@Composable
private fun PowerRows(form: HostSettingsForm, change: (HostSettings) -> Unit) {
    Toggle(R.string.mac_host_keep_awake, Icons.Outlined.Bedtime, form.keepsAwake, form.canChange) {
        change(HostSettings(keepMacAwake = it))
    }
    ControlsDivider()
    Toggle(R.string.mac_host_battery, Icons.Outlined.BatteryFull, form.keepsAwakeOnBattery, form.canChange) {
        change(HostSettings(keepAwakeOnBattery = it))
    }
    ControlsDivider()
    ScheduleRows(form, change)
    ControlsDivider()
    LidRow(form, change)
    ControlsDivider()
    ControlRow(stringResource(R.string.mac_host_daily_wake), Icons.Outlined.Alarm) {
        Value(form.wakeHour?.let(::hourText) ?: stringResource(R.string.mac_host_wake_off))
    }
}

@Composable
private fun ScheduleRows(form: HostSettingsForm, change: (HostSettings) -> Unit) {
    Toggle(R.string.mac_host_schedule, Icons.Outlined.Schedule, form.scheduled, form.canChange) {
        change(HostSettings(keepAwakeScheduleEnabled = it))
    }
    if (!form.scheduled || !form.canChange) return
    ControlsDivider()
    HourPicker(R.string.mac_host_from, Icons.Outlined.WbSunny, form.scheduleStartHour) {
        change(HostSettings(keepAwakeStartHour = it))
    }
    ControlsDivider()
    HourPicker(R.string.mac_host_until, Icons.Outlined.WbTwilight, form.scheduleEndHour) {
        change(HostSettings(keepAwakeEndHour = it))
    }
}

@Composable
private fun LidRow(form: HostSettingsForm, change: (HostSettings) -> Unit) {
    Toggle(R.string.mac_host_lid, Icons.Outlined.LaptopMac, form.runsWithLidClosed, form.lidSwitchEnabled) {
        change(HostSettings(keepRunningWithLidClosed = it))
    }
    if (form.showsLidNote) {
        Text(stringResource(R.string.mac_host_lid_first), style = PeeringText.caption, color = PeeringColors.muted)
    }
}

@Composable
private fun Toggle(title: Int, icon: androidx.compose.ui.graphics.vector.ImageVector, checked: Boolean, enabled: Boolean, onChange: (Boolean) -> Unit) {
    ControlRow(stringResource(title), icon) { PeeringSwitch(checked, onChange, enabled = enabled) }
}

@Composable
private fun HourPicker(title: Int, icon: androidx.compose.ui.graphics.vector.ImageVector, hour: Int, onPick: (Int) -> Unit) {
    ControlPicker(stringResource(title), icon, hour, (0..23).toList(), { hourText(it) }, onPick)
}

@Composable
private fun Value(text: String) {
    Text(text, style = PeeringText.subheadline, color = PeeringColors.muted)
}

private fun hourText(hour: Int): String = String.format(Locale.ROOT, "%02d:00", hour)
