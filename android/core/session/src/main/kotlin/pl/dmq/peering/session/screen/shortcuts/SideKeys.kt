package pl.dmq.peering.session.screen.shortcuts

/** What the first key beside the landscape picture does for the app in front, and which keys follow it. */
object SideKeys {
    enum class Kind { NAVIGATES, PLAYS, EDITS, TERMINAL }

    /** Bundle ids are matched by prefix, so a vendor's betas and editions land in the same kind. */
    private val kinds: List<Pair<Kind, List<String>>> = listOf(
        Kind.NAVIGATES to listOf(
            "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox", "company.thebrowser.Browser",
            "com.microsoft.edgemac", "com.brave.Browser", "com.apple.finder", "com.apple.systempreferences",
        ),
        Kind.PLAYS to listOf(
            "com.apple.Music", "com.apple.TV", "com.apple.QuickTimePlayerX", "org.videolan.vlc",
            "com.spotify.client", "com.colliderli.iina", "com.apple.podcasts",
        ),
        Kind.EDITS to listOf(
            "com.apple.dt.Xcode", "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "com.apple.TextEdit",
            "com.apple.iWork.Pages", "com.microsoft.Word", "com.sublimetext", "com.jetbrains", "dev.zed.Zed",
            "com.apple.Notes", "com.figma.Desktop",
        ),
        Kind.TERMINAL to listOf("com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp", "com.mitchellh.ghostty"),
    )

    fun kind(bundleId: String?): Kind? = bundleId?.let { id -> kinds.firstOrNull { (_, prefixes) -> prefixes.any(id::startsWith) }?.first }

    /** The app's own key, then [others] one per keystroke, [count] in all. */
    fun <Key> orbit(own: Key, others: List<Key>, count: Int, stroke: (Key) -> Pair<Int, Long>): List<Key> =
        (listOf(own) + others).distinctBy(stroke).take(count)
}
