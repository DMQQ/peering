package pl.dmq.peering.session.video

import kotlinx.serialization.json.JsonElement
import pl.dmq.peering.wire.CaptureCatalog
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.CaptureSourceDescriptor
import pl.dmq.peering.wire.MosaicLayout
import pl.dmq.peering.wire.RemoteCommand
import pl.dmq.peering.wire.SetCaptureSource

/**
 * Which capture source the phone is watching. A switch to a source of another pixel size owes the picture a new
 * config from the Mac; the same size owes none. The catalogue is the only thing that says a source's size, so a source
 * it does not describe owes nothing rather than a config that may never come.
 */
class SourceSelection(restored: CaptureSource? = null) {
    /** The source the picture is from, or null before one is known. */
    var chosen: CaptureSource? = restored
        private set

    /** Kept across reconnects: the source sent in the next hello, so the Mac can resume it. */
    var resumeSource: CaptureSource? = restored
        private set

    /** The last mosaic asked for, kept so the way back to it survives a visit to a single source. */
    var rememberedMosaic: MosaicLayout? = (restored as? CaptureSource.Mosaic)?.layout
        private set

    /** New configs the Mac still owes after switches. Each received config pays one back. */
    var configUpdatesOwed: Int = 0
        private set

    private var catalog: CaptureCatalog? = null

    /** Whether a window or app left the list and the one check for it has not run; [lostCheckDueAt] is set by the first [tick] that sees it. */
    private var lostCheckPending = false
    private var lostCheckDueAt: Double? = null

    fun forgetMosaic() {
        rememberedMosaic = null
    }

    fun choose(source: CaptureSource): RemoteCommand {
        val previous = chosen?.let(::descriptorFor)
        val next = descriptorFor(source)
        if (previous != null && next != null && previous.pixelSize != next.pixelSize) configUpdatesOwed += 1
        chosen = source
        resumeSource = source
        if (source is CaptureSource.Mosaic) source.layout?.let { rememberedMosaic = it }
        return SetCaptureSource(source)
    }

    /**
     * Records a catalogue. A display that is no longer offered is replaced by the first display at once, and the switch is
     * returned for the Mac. A window or app that left the list is given [LOST_SOURCE_GRACE_SECONDS] before [tick] leaves it,
     * because a catalogue is rebuilt from a fresh enumeration each time and a window can be missing from one and back in the
     * next. A mosaic has no catalogue row, so it is never treated as gone.
     */
    fun onCatalog(next: CaptureCatalog): RemoteCommand? {
        catalog = next
        val current = chosen ?: return null
        if (current is CaptureSource.Mosaic || descriptorFor(current) != null) return null
        if (current.standsAlone) {
            lostCheckPending = true
            return null
        }
        return leave(next)
    }

    /**
     * The switch to the first display once the pending check is due and the window or app is still missing from the latest
     * catalogue. Called on every tick of the link with its monotonic seconds. One check is pending at a time and a later
     * catalogue does not restart it: a steady stream of them would hold it off for good.
     */
    fun tick(nowSeconds: Double): RemoteCommand? {
        if (!lostCheckPending) return null
        val due = lostCheckDueAt ?: (nowSeconds + LOST_SOURCE_GRACE_SECONDS).also { lostCheckDueAt = it }
        if (nowSeconds < due) return null
        lostCheckPending = false
        lostCheckDueAt = null
        val known = catalog ?: return null
        val current = chosen ?: return null
        return if (known.hasLost(current.stableId)) leave(known) else null
    }

    private fun leave(known: CaptureCatalog): RemoteCommand? {
        val fallback = known.displays.firstOrNull()?.source
        if (fallback == null) {
            chosen = null
            resumeSource = null
            return null
        }
        return choose(fallback)
    }

    fun onVideoConfig() {
        if (configUpdatesOwed > 0) configUpdatesOwed -= 1
    }

    /** The resume source as the hello carries it, or null when there is none. */
    fun resumeSourceJson(): JsonElement? = resumeSource?.toJson()

    /** The map from taps on a view of the picture to the source, or null while the active source has no size. */
    fun inputTransform(viewWidth: Double, viewHeight: Double): InputTransform? =
        chosen?.let(::descriptorFor)?.let { InputTransform.fitted(it.pixelSize, viewWidth, viewHeight) }

    private fun descriptorFor(source: CaptureSource): CaptureSourceDescriptor? {
        val known = catalog ?: return null
        return (known.displays + known.applications + known.windows).firstOrNull { it.source == source }
    }

    private val CaptureSource.standsAlone: Boolean get() = this is CaptureSource.Window || this is CaptureSource.Application

    private companion object {
        const val LOST_SOURCE_GRACE_SECONDS = 2.0
    }
}
