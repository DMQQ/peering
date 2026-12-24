package pl.dmq.peering.session.tabs

import pl.dmq.peering.session.ports.VideoSink
import pl.dmq.peering.wire.AudioStreamConfig
import pl.dmq.peering.wire.EncodedAudioFrame
import pl.dmq.peering.wire.EncodedVideoFrame
import pl.dmq.peering.wire.VideoStreamConfig

/**
 * One session's way to the sink all open sessions share: only the shown one reaches it. The stream's config is kept, so
 * a session shown again can rebuild the decoder before the computer repeats it. Used on the main thread only.
 */
class GatedVideoSink(private val shared: VideoSink) : VideoSink {
    var isShown = false
        private set
    private var video: VideoStreamConfig? = null
    private var audio: AudioStreamConfig? = null

    override var onNeedsKeyframe: (() -> Unit)? = null
        set(value) {
            field = value
            if (isShown) shared.onNeedsKeyframe = value
        }

    override val decoderFailed: Boolean get() = isShown && shared.decoderFailed

    fun show() {
        if (isShown) return
        isShown = true
        shared.onNeedsKeyframe = onNeedsKeyframe
        video?.let(shared::onConfig)
        audio?.let(shared::onAudioConfig)
    }

    fun hide() {
        if (!isShown) return
        isShown = false
        shared.onNeedsKeyframe = null
        shared.onStop()
    }

    override fun onConfig(config: VideoStreamConfig) {
        video = config
        if (isShown) shared.onConfig(config)
    }

    override fun onFrame(frame: EncodedVideoFrame) {
        if (isShown) shared.onFrame(frame)
    }

    override fun onAudioConfig(config: AudioStreamConfig) {
        audio = config
        if (isShown) shared.onAudioConfig(config)
    }

    override fun onAudioFrame(frame: EncodedAudioFrame) {
        if (isShown) shared.onAudioFrame(frame)
    }

    override fun onStop() {
        video = null
        audio = null
        if (isShown) shared.onStop()
    }
}
