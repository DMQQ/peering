package pl.dmq.peering.session.video

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.video.VideoConfigWatch.Step

/** The cases of VideoConfigWatchTests.swift. */
class VideoConfigWatchTest {
    private val watch = VideoConfigWatch()

    /** Looks twice a second and returns every step that was not a wait with the time it was taken at. */
    private fun run(
        from: Double = 0.0,
        until: Double,
        picturesFrom: Double = Double.MAX_VALUE,
        configFrom: Double = Double.MAX_VALUE,
        appliesUntil: Double = Double.MAX_VALUE,
    ): List<Pair<Double, Step>> = generateSequence(from) { it + 0.5 }.takeWhile { it <= until }
        .map { it to watch.advance(it, hasConfig = it >= configFrom, picturesArrive = it >= picturesFrom, applies = it < appliesUntil) }
        .filter { it.second != Step.Wait }.toList()

    @Test
    fun nothingIsAskedBeforeTheFirstWaitHasPassed() {
        assertTrue(run(until = 2.5).isEmpty())
    }

    @Test
    fun aHostThatHasSentNothingIsAskedThreeTimesFurtherApartEachTimeAndGivenUpOnOnce() {
        assertEquals(listOf(3.0 to Step.Ask, 9.0 to Step.Ask, 21.0 to Step.Ask, 45.0 to Step.GiveUp), run(until = 120.0))
    }

    @Test
    fun aSlowHostThatDescribesItsStreamAtTwentySecondsWasAskedTwiceAndIsNeverGivenUpOn() {
        assertEquals(listOf(Step.Ask, Step.Ask), run(until = 120.0, configFrom = 20.0).map { it.second })
    }

    @Test
    fun picturesWithNoDescriptionMeanItWasLostSoTwoQuickAsksThenARedial() {
        assertEquals(listOf(3.0 to Step.Ask, 6.0 to Step.Ask, 12.0 to Step.Redial), run(until = 120.0, picturesFrom = 0.0))
    }

    @Test
    fun undescribedPicturesInTheMiddleOfALongWaitStartTheQuickRuleFromThatMoment() {
        val steps = run(until = 120.0, picturesFrom = 30.0)

        assertEquals(6, steps.size)
        assertEquals(listOf(33.0 to Step.Ask, 36.0 to Step.Ask, 42.0 to Step.Redial), steps.takeLast(3))
    }

    @Test
    fun aDescribedStreamOrAPausedPictureIsNeverAskedFor() {
        assertTrue(run(until = 120.0, configFrom = 0.0).isEmpty())
        assertTrue(run(until = 120.0, appliesUntil = 0.0).isEmpty())
    }

    @Test
    fun aPauseInTheMiddleOfTheWaitStartsItAgain() {
        run(until = 40.0)
        assertEquals(Step.Wait, watch.advance(40.5, hasConfig = false, picturesArrive = false, applies = false))

        assertEquals(listOf(44.0 to Step.Ask, 50.0 to Step.Ask, 62.0 to Step.Ask, 86.0 to Step.GiveUp), run(from = 41.0, until = 86.0))
    }

    @Test
    fun timeTheAppSpentFrozenIsNotTimeSpentWaiting() {
        run(until = 10.0)

        assertEquals(listOf(76.0 to Step.Ask, 82.0 to Step.Ask), run(from = 73.0, until = 83.0))
    }

    @Test
    fun aDescriptionJustBeforeTheBoundEndsTheWatch() {
        assertFalse(run(until = 200.0, configFrom = 44.0).any { it.second == Step.GiveUp })
    }
}
