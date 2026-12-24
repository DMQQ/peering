package pl.dmq.peering.session.screen

import pl.dmq.peering.session.screen.viewport.ViewRect
import pl.dmq.peering.session.screen.viewport.ViewSize
import pl.dmq.peering.wire.CaptureCatalog
import pl.dmq.peering.wire.CaptureSource

/** The one app or window the picture shows; [closeWindowId] only where it is plain which window is meant. */
data class CastSource(val name: String?, val closeWindowId: Long?)

/** Where the bar's top left corner goes, and how wide its name may be. */
data class WindowBarSpot(val left: Double, val top: Double, val nameWidth: Double)

object WindowBarRules {
    const val HEIGHT = 44.0

    private const val FITTED_LIMIT = 1.01

    /** A window nearer to an edge than this has nothing left to hang the bar on. */
    private const val EDGE_REACH = 60.0

    /** [shownSourceId] is the source of the picture that arrived, not merely the one asked for. */
    fun cast(chosen: CaptureSource?, shownSourceId: String?, catalog: CaptureCatalog?): CastSource? {
        if (chosen == null || chosen.stableId != shownSourceId) return null
        return when (chosen) {
            is CaptureSource.Window -> CastSource(catalog?.windows?.firstOrNull { it.source == chosen }?.subtitle, chosen.id)
            is CaptureSource.Application -> castApplication(chosen, catalog)
            else -> null
        }
    }

    private fun castApplication(chosen: CaptureSource.Application, catalog: CaptureCatalog?): CastSource {
        val descriptor = catalog?.applications?.firstOrNull { it.source == chosen }
        val windows = descriptor?.bundleIdentifier
            ?.let { bundle -> catalog.windows.filter { it.bundleIdentifier == bundle } }
            .orEmpty()
        return CastSource(descriptor?.title, (windows.singleOrNull()?.source as? CaptureSource.Window)?.id)
    }

    /** Just above the window's top left corner, held below the status bar; null while zoomed, when that corner is off screen. */
    fun place(window: ViewRect, canvas: ViewSize, zoom: Double, safeTop: Double): WindowBarSpot? {
        if (zoom > FITTED_LIMIT || window.bottom <= EDGE_REACH || window.top >= canvas.height - EDGE_REACH) return null
        val top = maxOf(window.top - HEIGHT - 2, safeTop + 2)
        val left = window.left.coerceAtLeast(8.0).coerceAtMost(maxOf(canvas.width - 120, 8.0))
        return WindowBarSpot(left, top, maxOf(canvas.width - left - 16 - 72, 40.0))
    }
}
