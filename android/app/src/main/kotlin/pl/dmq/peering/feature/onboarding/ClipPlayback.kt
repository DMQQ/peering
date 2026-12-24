package pl.dmq.peering.feature.onboarding

/** What a clip's player should do next. */
internal sealed interface ClipCommand {
    data object Play : ClipCommand

    data object Pause : ClipCommand

    data class StartAfter(val millis: Long) : ClipCommand

    data class RewindAfter(val millis: Long) : ClipCommand

    data object Restart : ClipCommand
}

/** When a clip starts, holds and goes back to its first frame (ClipReel.swift). */
internal class ClipPlayback(private val fadesOut: Boolean) {
    private var wanted = false
    private var loaded = false
    private var replays = 0

    var hasEnded = false
        private set

    /** [replay] counts the times it was asked to start over. */
    fun update(isPlaying: Boolean, replay: Int): ClipCommand? {
        val asksAgain = replay != replays
        replays = replay
        if (isPlaying == wanted && !asksAgain) return null
        wanted = isPlaying
        if (asksAgain) {
            hasEnded = false
            return if (loaded) ClipCommand.Restart else ClipCommand.StartAfter(0)
        }
        return when {
            isPlaying && hasEnded -> null
            isPlaying && loaded -> ClipCommand.Play
            isPlaying -> ClipCommand.StartAfter(SETTLE_MS)
            // A page left behind plays on while the next dissolves over it, and only then goes back to its start.
            !fadesOut && loaded -> ClipCommand.RewindAfter(REWIND_MS)
            else -> ClipCommand.Pause
        }
    }

    fun loaded() {
        loaded = true
    }

    /** True the first time, so the end is told once even with a lead-out. */
    fun end(): Boolean {
        if (hasEnded || !wanted) return false
        hasEnded = true
        return true
    }

    fun rewound() {
        hasEnded = false
    }

    private companion object {
        /** Long enough for the page's words to arrive, which starting a decoder under them made stutter. */
        const val SETTLE_MS = 1_200L
        const val REWIND_MS = 1_000L
    }
}
