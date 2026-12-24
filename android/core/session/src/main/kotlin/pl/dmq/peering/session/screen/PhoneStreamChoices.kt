package pl.dmq.peering.session.screen

import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.wire.HostSettings

/**
 * This phone's own choices for how a computer streams to it, sent when a session becomes ready. Capture is always full size;
 * a choice not yet made is not sent, so the computer's stored value is never overridden by a default nobody picked.
 */
class PhoneStreamChoices(private val store: KeyValueStore) {
    val patch: HostSettings
        get() = HostSettings(
            captureResolution = "full",
            captureFrameRate = store.read(FRAME_RATE)?.toIntOrNull(),
            captureCodec = store.read(CODEC),
            screenScale = store.read(SCREEN_SCALE)?.toIntOrNull(),
        )

    /** Keeps the stream fields and the codec; the rest belong to the computer, which stores them itself. */
    fun remember(patch: HostSettings) {
        patch.captureFrameRate?.let { store.write(FRAME_RATE, it.toString()) }
        patch.screenScale?.let { store.write(SCREEN_SCALE, it.toString()) }
        patch.captureCodec?.let { store.write(CODEC, it) }
    }

    companion object {
        private const val FRAME_RATE = "macCaptureFrameRate"
        private const val SCREEN_SCALE = "macScreenScale"
        private const val CODEC = "macCaptureCodec"

        /** Choices that are not kept past this object, for a session whose owner stores none. */
        fun unstored(): PhoneStreamChoices {
            val values = mutableMapOf<String, String>()
            return PhoneStreamChoices(object : KeyValueStore {
                override fun read(key: String): String? = values[key]

                override fun write(key: String, value: String) {
                    values[key] = value
                }
            })
        }
    }
}
