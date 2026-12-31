package pl.dmq.peering.session.screen

import pl.dmq.peering.wire.HostSettings

/**
 * What the computer's settings controls show: [reported] is what the connected computer says, [chosen] this phone's stored
 * choices, and [lastReported] what the computer last said before it was left.
 */
data class HostSettingsForm(
    val chosen: HostSettings,
    val reported: HostSettings?,
    val canChange: Boolean,
    val lastReported: HostSettings? = null,
) {
    val frameRate: Int get() = shown { it.captureFrameRate } ?: DEFAULT_FRAME_RATE
    val codec: String get() = shown { it.captureCodec } ?: DEFAULT_CODEC
    val screenScale: Int get() = chosen.screenScale ?: 0
    val screenScaleSteps: Int get() = shown { it.screenScaleSteps } ?: DEFAULT_STEPS
    val computerScreenScale: Int get() = reported?.screenScale ?: 0
    val keepsAwake: Boolean get() = shown { it.keepMacAwake } == true
    val keepsAwakeOnBattery: Boolean get() = shown { it.keepAwakeOnBattery } == true
    val scheduled: Boolean get() = shown { it.keepAwakeScheduleEnabled } == true
    val scheduleStartHour: Int get() = shown { it.keepAwakeStartHour } ?: DEFAULT_START_HOUR
    val scheduleEndHour: Int get() = shown { it.keepAwakeEndHour } ?: DEFAULT_END_HOUR
    val runsWithLidClosed: Boolean get() = shown { it.keepRunningWithLidClosed } == true
    val wakeHour: Int? get() = shown { it.wakeScheduleHour }

    /** Turning it on the first time needs a password typed at the computer, so until then it can only be turned off. */
    val lidSwitchEnabled: Boolean get() = canChange && (shown { it.lidCloseRuleInstalled } == true || runsWithLidClosed)
    val showsLidNote: Boolean get() = shown { it.lidCloseRuleInstalled } != true && !runsWithLidClosed

    /** The session screen's slider: only a connected computer that reports display modes has any to step through. */
    val offersScreenSize: Boolean get() = canChange && (reported?.screenScaleSteps ?: 0) > 0

    private fun <T> shown(setting: (HostSettings) -> T?): T? =
        reported?.let(setting) ?: setting(chosen) ?: lastReported?.let(setting)

    private companion object {
        const val DEFAULT_FRAME_RATE = 60
        const val DEFAULT_CODEC = "hevc"
        const val DEFAULT_STEPS = 4
        const val DEFAULT_START_HOUR = 8
        const val DEFAULT_END_HOUR = 20
    }
}
