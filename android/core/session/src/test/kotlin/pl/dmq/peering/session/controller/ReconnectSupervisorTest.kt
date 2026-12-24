@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.ports.Clock
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

class ReconnectSupervisorTest {
    private var nowSeconds = 0.0
    private val clock = object : Clock {
        override fun monotonicSeconds() = nowSeconds
        override fun unixSeconds() = 0L
    }

    @Test
    fun theWaitsFollowTheIphoneLadderAndStopAfterItsEightSteps() {
        val supervisor = ReconnectSupervisor(clock)

        val steps = generateSequence { supervisor.nextStep() }.toList()

        assertEquals(
            listOf(250.milliseconds, 750.milliseconds, 2.seconds, 4.seconds, 7.seconds, 10.seconds, 15.seconds, 20.seconds),
            steps,
        )
        assertEquals(8, supervisor.attempt)
    }

    @Test
    fun aPictureRestartsTheLadderFromItsShortestStep() {
        val supervisor = ReconnectSupervisor(clock)
        supervisor.nextStep()
        supervisor.nextStep()

        supervisor.pictureArrived()

        assertEquals(0, supervisor.attempt)
        assertEquals(250.milliseconds, supervisor.nextStep())
    }

    @Test
    fun aNetworkChangeEndsAWaitThatIsAlreadyRunning() = runTest {
        val supervisor = ReconnectSupervisor(clock)
        var finished = false
        backgroundScope.launch {
            supervisor.waitFor(10.seconds)
            finished = true
        }
        runCurrent()
        assertFalse(finished)

        supervisor.networkChanged()
        runCurrent()

        assertTrue(finished)
        assertEquals(0L, testScheduler.currentTime)
    }

    @Test
    fun aWaitReportsWhenItEnds() = runTest {
        nowSeconds = 12.0
        val supervisor = ReconnectSupervisor(clock)
        var reported: Double? = null
        backgroundScope.launch { supervisor.waitFor(8.seconds) { reported = it } }
        runCurrent()

        assertEquals(20.0, reported!!, 0.0)
    }

    @Test
    fun retryNowEndsTheWaitThatIsRunningAtOnce() = runTest {
        val supervisor = ReconnectSupervisor(clock)
        var finished = false
        backgroundScope.launch {
            supervisor.waitFor(10.seconds)
            finished = true
        }
        runCurrent()

        supervisor.retryNow()
        runCurrent()

        assertTrue(finished)
        assertEquals(0L, testScheduler.currentTime)
    }

    @Test
    fun aRetryAskedBetweenWaitsDoesNotCutTheNextOneShort() = runTest {
        val supervisor = ReconnectSupervisor(clock)
        supervisor.retryNow()
        var finished = false
        backgroundScope.launch {
            supervisor.waitFor(10.seconds)
            finished = true
        }
        runCurrent()

        assertFalse(finished)
    }

    @Test
    fun theWindowClosesTheLadderNinetySecondsAfterTheFirstDrop() {
        val supervisor = ReconnectSupervisor(clock)
        supervisor.nextStep()

        nowSeconds = 90.0

        assertNull(supervisor.nextStep())
    }

    @Test
    fun aPictureOpensAFreshWindow() {
        val supervisor = ReconnectSupervisor(clock)
        supervisor.nextStep()
        nowSeconds = 100.0

        supervisor.pictureArrived()

        assertEquals(250.milliseconds, supervisor.nextStep())
    }
}
