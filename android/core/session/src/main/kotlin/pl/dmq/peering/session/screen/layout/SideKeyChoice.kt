package pl.dmq.peering.session.screen.layout

import pl.dmq.peering.wire.Modifiers

/** What the small key beside the joystick does for the computer's frontmost app. Null means plain Back. */
object SideKeyChoice {
    enum class ApplicationKind { NAVIGATES, PLAYS, EDITS, TERMINAL }

    val back = SideKey("side.back", 123, Modifiers(Modifiers.COMMAND))
    private val playPause = SideKey("side.playpause", 49, Modifiers(0))
    private val interrupt = SideKey("side.interrupt", 8, Modifiers(Modifiers.CONTROL))
    private val undo = SideKey("general.undo", 6, Modifiers(Modifiers.COMMAND))

    /** Bundle ids are matched by prefix, so a vendor's betas and editions land in the same kind. */
    private val kinds: List<Pair<ApplicationKind, List<String>>> = listOf(
        ApplicationKind.NAVIGATES to listOf(
            "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox", "company.thebrowser.Browser",
            "com.microsoft.edgemac", "com.brave.Browser", "com.apple.finder", "com.apple.systempreferences",
        ),
        ApplicationKind.PLAYS to listOf(
            "com.apple.Music", "com.apple.TV", "com.apple.QuickTimePlayerX", "org.videolan.vlc",
            "com.spotify.client", "com.colliderli.iina", "com.apple.podcasts",
        ),
        ApplicationKind.EDITS to listOf(
            "com.apple.dt.Xcode", "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "com.apple.TextEdit",
            "com.apple.iWork.Pages", "com.microsoft.Word", "com.sublimetext", "com.jetbrains", "dev.zed.Zed",
            "com.apple.Notes", "com.figma.Desktop",
        ),
        ApplicationKind.TERMINAL to listOf(
            "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp", "com.mitchellh.ghostty",
        ),
    )

    fun kind(bundleId: String?): ApplicationKind? {
        if (bundleId == null) return null
        return kinds.firstOrNull { (_, prefixes) -> prefixes.any(bundleId::startsWith) }?.first
    }

    /** A known kind decides; any other app keeps Back. */
    fun action(bundleId: String?): SideKey? = when (kind(bundleId)) {
        ApplicationKind.PLAYS -> playPause
        ApplicationKind.EDITS -> undo
        ApplicationKind.TERMINAL -> interrupt
        ApplicationKind.NAVIGATES, null -> null
    }

    /** The app's own key (Back where none fits) first, then the app's fixed shortcuts, one per keystroke. */
    fun orbit(bundleId: String?, fallback: List<SideKey>, count: Int): List<SideKey> =
        (listOf(action(bundleId) ?: back) + fallback).distinctBy { it.keyCode to it.modifiers }.take(count)
}
