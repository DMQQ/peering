package pl.dmq.peering.session.screen

/** What the stream delivered so far on one link: pictures and their bytes, both only growing. */
data class VideoCounters(val frames: Long, val bytes: Long)

data class VideoRate(val framesPerSecond: Double = 0.0, val kilobitsPerSecond: Double = 0.0)

/** The picture's frame rate and bit rate from counters read now and then, smoothed so the figures do not jitter. */
class VideoRateMeter {
    private var last: Pair<VideoCounters, Double>? = null
    var rate = VideoRate()
        private set

    fun sample(counters: VideoCounters, atSeconds: Double): VideoRate {
        val previous = last
        last = counters to atSeconds
        if (previous == null) return rate
        val (before, then) = previous
        val elapsed = atSeconds - then
        if (counters.frames < before.frames || counters.bytes < before.bytes) {
            rate = VideoRate()
        } else if (elapsed > 0) {
            val frames = (counters.frames - before.frames) / elapsed
            val kilobits = (counters.bytes - before.bytes) * BITS_PER_BYTE / BITS_PER_KILOBIT / elapsed
            rate = VideoRate(smoothed(rate.framesPerSecond, frames), smoothed(rate.kilobitsPerSecond, kilobits))
        }
        return rate
    }

    private fun smoothed(held: Double, fresh: Double): Double = if (held == 0.0) fresh else held * KEPT + fresh * (1 - KEPT)

    private companion object {
        const val KEPT = 0.6
        const val BITS_PER_BYTE = 8.0
        const val BITS_PER_KILOBIT = 1000.0
    }
}
