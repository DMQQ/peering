package pl.dmq.peering.wire

import kotlinx.serialization.Serializable

/**
 * Settings of the computer's host app: a patch from the phone, where null means leave alone, and the full state from the
 * host. [screenScaleSteps], [wakeScheduleHour] and [lidCloseRuleInstalled] are state only; [sleepNow] is an action that only
 * a patch carries.
 */
@Serializable
data class HostSettings(
    /** `full`, `threeQuarter` or `half`. */
    val captureResolution: String? = null,
    val captureFrameRate: Int? = null,
    /** `hevc` or `h264`. */
    val captureCodec: String? = null,
    val screenScale: Int? = null,
    val screenScaleSteps: Int? = null,
    val keepMacAwake: Boolean? = null,
    val keepAwakeOnBattery: Boolean? = null,
    val keepAwakeScheduleEnabled: Boolean? = null,
    val keepAwakeStartHour: Int? = null,
    val keepAwakeEndHour: Int? = null,
    val wakeScheduleHour: Int? = null,
    val keepRunningWithLidClosed: Boolean? = null,
    val lidCloseRuleInstalled: Boolean? = null,
    val sleepNow: Boolean? = null,
) {
    /** Whether the patch carries a stream field, which the host keeps for the sender's session only. */
    val carriesStreamPreferences: Boolean
        get() = captureResolution != null || captureFrameRate != null || screenScale != null

    /** These settings with [patch] laid over them, to show a change before the host answers. The lid setting waits for that answer: the host may refuse it. */
    fun applying(patch: HostSettings): HostSettings = copy(
        captureResolution = patch.captureResolution ?: captureResolution,
        captureFrameRate = patch.captureFrameRate ?: captureFrameRate,
        captureCodec = patch.captureCodec ?: captureCodec,
        screenScale = patch.screenScale ?: screenScale,
        keepMacAwake = patch.keepMacAwake ?: keepMacAwake,
        keepAwakeOnBattery = patch.keepAwakeOnBattery ?: keepAwakeOnBattery,
        keepAwakeScheduleEnabled = patch.keepAwakeScheduleEnabled ?: keepAwakeScheduleEnabled,
        keepAwakeStartHour = patch.keepAwakeStartHour ?: keepAwakeStartHour,
        keepAwakeEndHour = patch.keepAwakeEndHour ?: keepAwakeEndHour,
    )
}
