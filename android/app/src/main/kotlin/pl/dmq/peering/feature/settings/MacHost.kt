package pl.dmq.peering.feature.settings

import pl.dmq.peering.wire.HostSettings

/**
 * The computer's settings as the Settings tab has them: [live] is what the connected computer reports, null with none
 * to change, and [choices] is what this phone asks every computer for.
 */
data class MacHost(val live: HostSettings?, val choices: HostSettings, val change: (HostSettings) -> Unit) {
    val canChange: Boolean get() = live != null

    /** The computer's value when it has said one, else what was chosen here, else the computer's own default. */
    val frameRate: Int get() = live?.captureFrameRate ?: choices.captureFrameRate ?: DEFAULT_FRAME_RATE
    val codec: String get() = live?.captureCodec ?: choices.captureCodec ?: CODEC_HEVC
    val screenScale: Int get() = choices.screenScale ?: 0
    val screenScaleSteps: Int get() = live?.screenScaleSteps ?: DEFAULT_SCALE_STEPS

    /** Switching lid close on needs a password typed at the computer the first time, so until then it only turns off. */
    val canToggleLidClosed: Boolean get() = live?.lidCloseRuleInstalled == true || live?.keepRunningWithLidClosed == true

    companion object {
        const val DEFAULT_FRAME_RATE = 60
        const val DEFAULT_SCALE_STEPS = 4
        const val DEFAULT_START_HOUR = 8
        const val DEFAULT_END_HOUR = 20
        const val CODEC_HEVC = "hevc"
        const val CODEC_H264 = "h264"
    }
}
