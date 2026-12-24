package pl.dmq.peering.session.screen

import pl.dmq.peering.wire.HostSettings

/** What the computer's settings controls show: [chosen] is this phone's stored choices, [reported] the computer's own state. */
data class HostSettingsForm(val chosen: HostSettings, val reported: HostSettings?, val canChange: Boolean) {
    val frameRate: Int get() = reported?.captureFrameRate ?: chosen.captureFrameRate ?: DEFAULT_FRAME_RATE
    val codec: String get() = reported?.captureCodec ?: chosen.captureCodec ?: DEFAULT_CODEC
    val screenScale: Int get() = chosen.screenScale ?: 0
    val screenScaleSteps: Int get() = reported?.screenScaleSteps ?: DEFAULT_STEPS
    val computerScreenScale: Int get() = reported?.screenScale ?: 0
    val keepsAwake: Boolean get() = reported?.keepMacAwake == true
    val keepsAwakeOnBattery: Boolean get() = reported?.keepAwakeOnBattery == true
    val scheduled: Boolean get() = reported?.keepAwakeScheduleEnabled == true
    val scheduleStartHour: Int get() = reported?.keepAwakeStartHour ?: DEFAULT_START_HOUR
    val scheduleEndHour: Int get() = reported?.keepAwakeEndHour ?: DEFAULT_END_HOUR
    val runsWithLidClosed: Boolean get() = reported?.keepRunningWithLidClosed == true
    val wakeHour: Int? get() = reported?.wakeScheduleHour

    /** Turning it on the first time needs a password typed at the computer, so until then it can only be turned off. */
    val lidSwitchEnabled: Boolean get() = canChange && (reported?.lidCloseRuleInstalled == true || runsWithLidClosed)
    val showsLidNote: Boolean get() = reported?.lidCloseRuleInstalled != true && !runsWithLidClosed

    /** The session screen's slider: only a connected computer that reports display modes has any to step through. */
    val offersScreenSize: Boolean get() = canChange && (reported?.screenScaleSteps ?: 0) > 0

    private companion object {
        const val DEFAULT_FRAME_RATE = 60
        const val DEFAULT_CODEC = "hevc"
        const val DEFAULT_STEPS = 4
        const val DEFAULT_START_HOUR = 8
        const val DEFAULT_END_HOUR = 20
    }
}
