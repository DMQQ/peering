package pl.dmq.peering.session.screen.shortcuts

import pl.dmq.peering.wire.CaptureSourceKind
import pl.dmq.peering.wire.FrontmostApp

/** The app the person is working in, which suggested shortcuts are picked for. */
data class SuggestionContext(val applicationName: String, val bundleId: String?, val isTyping: Boolean) {
    /** The source the phone is watching. */
    data class Watched(val kind: CaptureSourceKind, val title: String, val subtitle: String?, val bundleId: String?)

    companion object {
        /** The watched application or window, since it is what the person sees; otherwise the app in front, if any. */
        fun choose(watched: Watched?, frontmost: FrontmostApp?, isTyping: Boolean): SuggestionContext? {
            if (watched != null && watched.kind != CaptureSourceKind.DISPLAY) {
                val name = if (watched.kind == CaptureSourceKind.WINDOW) watched.subtitle ?: watched.title else watched.title
                return SuggestionContext(name, watched.bundleId, isTyping)
            }
            val name = frontmost?.name ?: frontmost?.bundleIdentifier
            if (name.isNullOrEmpty()) return null
            return SuggestionContext(name, frontmost?.bundleIdentifier, isTyping)
        }
    }
}
