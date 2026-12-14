package pl.dmq.peering.session.video

import pl.dmq.peering.wire.CaptureCatalog
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.VideoStreamConfig
import kotlin.math.abs

/**
 * What the person is looking at: which source, at what size. Comparing two decides whether their zoom survives the change.
 * [contentMovesOnItsOwn] is carried rather than looked up again because the picture and the catalogue it was named from are
 * not read at the same moment.
 */
data class PictureIdentity(
    /** The capture source this phone believes the picture belongs to. Null before the catalogue named it. */
    val sourceId: String?,
    val pixelWidth: Double,
    val pixelHeight: Double,
    val contentMovesOnItsOwn: Boolean,
) {
    enum class Change { Unchanged, Resized, Replaced }

    fun change(to: PictureIdentity): Change {
        // The names are compared only when both ends have one: a picture described before the catalogue arrived is
        // nameless, and the name catching up with it is not a source change.
        if (sourceId != null && to.sourceId != null && sourceId != to.sourceId) return Change.Replaced
        if (pixelWidth == to.pixelWidth && pixelHeight == to.pixelHeight) return Change.Unchanged
        // The same source at the same shape, only encoded larger or smaller (a lane or quality switch): what the person was
        // looking at is unchanged, so their zoom stays.
        if (sourceId != null && sourceId == to.sourceId && hasSameShape(to)) return Change.Resized
        return if (contentMovesOnItsOwn) Change.Resized else Change.Replaced
    }

    private fun hasSameShape(other: PictureIdentity): Boolean {
        if (pixelHeight <= 0 || other.pixelHeight <= 0) return false
        val mine = pixelWidth / pixelHeight
        val theirs = other.pixelWidth / other.pixelHeight
        return abs(mine - theirs) / mine < SAME_SHAPE_TOLERANCE
    }

    companion object {
        private const val SAME_SHAPE_TOLERANCE = 0.01

        /** The picture a video config describes, named as far as this end can name it. */
        fun forStream(config: VideoStreamConfig, catalog: CaptureCatalog?, source: CaptureSource? = null): PictureIdentity {
            val descriptor = catalog?.let { it.displays + it.applications + it.windows }?.firstOrNull { it.id == config.sourceID }
            // A mosaic is known without the catalogue, because this end built it: it has no row there and never will. Left to
            // the descriptor lookup it would read as a window, and a window keeps its magnification across a resize.
            val movesOnItsOwn = if (source?.stableId == config.sourceID && source is CaptureSource.Mosaic) {
                false
            } else {
                descriptor?.source?.contentMovesOnItsOwn ?: true
            }
            return PictureIdentity(config.sourceID, config.pixelWidth.toDouble(), config.pixelHeight.toDouble(), movesOnItsOwn)
        }
    }
}
