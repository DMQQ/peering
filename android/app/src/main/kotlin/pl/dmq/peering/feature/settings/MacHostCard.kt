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
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import java.util.Locale
import kotlin.math.roundToInt
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.ControlPicker
import pl.dmq.peering.ui.kit.ControlRow
import pl.dmq.peering.ui.kit.ControlsCard
import pl.dmq.peering.ui.kit.ControlsDivider
import pl.dmq.peering.ui.kit.PeeringSwitch
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.wire.HostSettings

/** The computer's own settings, changed from here (SettingsTab+MacHost.swift). */
@Composable
internal fun MacHostCard(host: MacHost) {
    val footer = if (host.canChange) R.string.mac_host_footer_connected else R.string.mac_host_footer_offline
    ControlsCard(stringResource(R.string.mac_host_heading), footer = stringResource(footer)) {
        StreamRows(host)
        ControlsDivider()
        Column(Modifier.alpha(if (host.canChange) 1f else 0.5f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            PowerRows(host)
        }
    }
}

@Composable
private fun StreamRows(host: MacHost) {
    ControlPicker(
        title = stringResource(R.string.mac_host_frame_rate),
        icon = Icons.Outlined.Speed,
        selected = host.frameRate,
        options = listOf(30, 60),
        optionTitle = { "$it fps" },
        onSelect = { host.change(HostSettings(captureFrameRate = it)) },
    )
    ControlsDivider()
    ControlPicker(
        title = stringResource(R.string.mac_host_codec),
        icon = Icons.Outlined.Movie,
        selected = host.codec,
        options = listOf(MacHost.CODEC_HEVC, MacHost.CODEC_H264),
        optionTitle = { if (it == MacHost.CODEC_H264) "H.264" else "HEVC" },
        onSelect = { host.change(HostSettings(captureCodec = it)) },
    )
    ControlsDivider()
    ScreenSizeRows(host)
}

@Composable
private fun ScreenSizeRows(host: MacHost) {
    var step by remember(host.screenScale) { mutableFloatStateOf(host.screenScale.toFloat()) }
    ControlRow(stringResource(R.string.mac_host_screen_size), Icons.Outlined.FormatSize) {
        val shown = step.roundToInt()
        Value(if (shown == 0) stringResource(R.string.mac_host_normal) else "+$shown")
    }
    Slider(
        value = step,
        onValueChange = { step = it },
        onValueChangeFinished = { host.change(HostSettings(screenScale = step.roundToInt())) },
        valueRange = 0f..host.screenScaleSteps.toFloat(),
        steps = (host.screenScaleSteps - 1).coerceAtLeast(0),
        colors = SliderDefaults.colors(thumbColor = PeeringColors.accent, activeTrackColor = PeeringColors.accent),
    )
}

@Composable
private fun PowerRows(host: MacHost) {
    val live = host.live
    Toggle(R.string.mac_host_keep_awake, Icons.Outlined.Bedtime, live?.keepMacAwake == true, host.canChange) {
        host.change(HostSettings(keepMacAwake = it))
    }
    ControlsDivider()
    Toggle(R.string.mac_host_battery, Icons.Outlined.BatteryFull, live?.keepAwakeOnBattery == true, host.canChange) {
        host.change(HostSettings(keepAwakeOnBattery = it))
    }
    ControlsDivider()
    ScheduleRows(host)
    ControlsDivider()
    LidRow(host)
    ControlsDivider()
    ControlRow(stringResource(R.string.mac_host_daily_wake), Icons.Outlined.Alarm) {
        Value(live?.wakeScheduleHour?.let(::hourText) ?: stringResource(R.string.mac_host_wake_off))
    }
}

@Composable
private fun ScheduleRows(host: MacHost) {
    val scheduled = host.live?.keepAwakeScheduleEnabled == true
    Toggle(R.string.mac_host_schedule, Icons.Outlined.Schedule, scheduled, host.canChange) {
        host.change(HostSettings(keepAwakeScheduleEnabled = it))
    }
    if (!scheduled || !host.canChange) return
    ControlsDivider()
    HourPicker(R.string.mac_host_from, Icons.Outlined.WbSunny, host.live?.keepAwakeStartHour ?: MacHost.DEFAULT_START_HOUR) {
        host.change(HostSettings(keepAwakeStartHour = it))
    }
    ControlsDivider()
    HourPicker(R.string.mac_host_until, Icons.Outlined.WbTwilight, host.live?.keepAwakeEndHour ?: MacHost.DEFAULT_END_HOUR) {
        host.change(HostSettings(keepAwakeEndHour = it))
    }
}

@Composable
private fun LidRow(host: MacHost) {
    val on = host.live?.keepRunningWithLidClosed == true
    Toggle(R.string.mac_host_lid, Icons.Outlined.LaptopMac, on, host.canChange && host.canToggleLidClosed) {
        host.change(HostSettings(keepRunningWithLidClosed = it))
    }
    if (host.live?.lidCloseRuleInstalled != true && !on) {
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
