package pl.dmq.peering.feature.onboarding

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ClipPlaybackTest {
    private val step = ClipPlayback(fadesOut = true)

    private fun started(playback: ClipPlayback) {
        playback.update(isPlaying = true, replay = 0)
        playback.loaded()
    }

    @Test
    fun aClipWaitsForThePageToArriveBeforeItStarts() {
        assertEquals(ClipCommand.StartAfter(1_200), step.update(isPlaying = true, replay = 0))
    }

    @Test
    fun anEndedClipStaysEndedUntilAskedAgain() {
        started(step)
        assertTrue(step.end())
        assertFalse(step.end())
        step.update(isPlaying = false, replay = 0)
        assertNull(step.update(isPlaying = true, replay = 0))

        assertEquals(ClipCommand.Restart, step.update(isPlaying = true, replay = 1))
        assertFalse(step.hasEnded)
    }

    @Test
    fun aReelClipGoesBackToItsStartOnlyOnceItsPageIsGone() {
        val reel = ClipPlayback(fadesOut = false)
        started(reel)
        assertEquals(ClipCommand.RewindAfter(1_000), reel.update(isPlaying = false, replay = 0))
    }
}
