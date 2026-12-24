package pl.dmq.peering.session.terminal

/** Where the shell's output is scrolled to, in pixels up from its last line. */
object LogScroll {
    /**
     * After [added] pixels of new output: stays at the bottom when within [slack] of it or while [typing], otherwise
     * keeps the same lines in view.
     */
    fun follow(fromBottom: Float, added: Float, slack: Float, typing: Boolean): Float =
        if (typing || fromBottom <= slack) 0f else (fromBottom + added).coerceAtLeast(0f)
}
