package pl.dmq.peering.session.controller

import java.util.concurrent.atomic.AtomicLong
import pl.dmq.peering.session.ports.VideoSink
import pl.dmq.peering.wire.AudioStreamConfig
import pl.dmq.peering.wire.EncodedAudioFrame
import pl.dmq.peering.wire.EncodedVideoFrame
import pl.dmq.peering.wire.VideoStreamConfig

/** Passes everything to [inner] and keeps the last config, so the session can say what the stream is. */
internal class StreamRecord(private val inner: VideoSink) : VideoSink {
    @Volatile
    var config: VideoStreamConfig? = null
        private set

    override fun onConfig(config: VideoStreamConfig) {
        this.config = config
        inner.onConfig(config)
    }

    private val received = AtomicLong()

    /** Bytes of every picture passed on, which the bit rate shown to the user is measured from. */
    val pictureBytes: Long get() = received.get()

    override fun onFrame(frame: EncodedVideoFrame) {
        received.addAndGet(frame.data.size.toLong())
        inner.onFrame(frame)
    }

    override fun onAudioConfig(config: AudioStreamConfig) = inner.onAudioConfig(config)

    override fun onAudioFrame(frame: EncodedAudioFrame) = inner.onAudioFrame(frame)

    override var onNeedsKeyframe: (() -> Unit)?
        get() = inner.onNeedsKeyframe
        set(value) {
            inner.onNeedsKeyframe = value
        }

    override val decoderFailed: Boolean get() = inner.decoderFailed

    override fun onStop() {
        config = null
        inner.onStop()
    }
}
