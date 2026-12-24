package pl.dmq.peering.feature.stage

import pl.dmq.peering.session.recovery.LinkRecoveryIndicator.Stage

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ReconnectCardGateTest {
    private val stall = Stage.WaitingForHost

    @Test
    fun aBlipShorterThanTheDebounceNeverShowsTheCard() {
        val gate = ReconnectCardGate()
        gate.update(stall, linkRecovered = false, nowMs = 0)
        gate.advance(449)
        assertFalse(gate.present)
        gate.update(null, linkRecovered = true, nowMs = 449)
        gate.advance(10_000)
        assertFalse(gate.present)
        assertNull(gate.nextWakeMs())
    }

    @Test
    fun theCardShowsOnceTheStageHasLastedTheDebounce() {
        val gate = ReconnectCardGate()
        gate.update(stall, linkRecovered = false, nowMs = 0)
        assertEquals(450L, gate.nextWakeMs())
        gate.advance(450)
        assertTrue(gate.present && gate.visible)
        assertEquals(stall, gate.stage)
    }

    @Test
    fun aRecoveredLinkFinishesThenFadesOutAsOnePiece() {
        val gate = shown()
        gate.update(null, linkRecovered = true, nowMs = 1_000)
        assertTrue(gate.recovered && gate.visible)
        assertEquals(1_550L, gate.nextWakeMs())
        gate.advance(1_550)
        assertTrue(gate.present && !gate.visible)
        assertEquals(1_775L, gate.nextWakeMs())
        gate.advance(1_775)
        assertFalse(gate.present)
    }

    @Test
    fun aStallThatReturnsWhileTheCardFinishesCarriesOnTheSameCard() {
        val gate = shown()
        gate.update(null, linkRecovered = true, nowMs = 1_000)
        gate.update(stall, linkRecovered = false, nowMs = 1_500)
        assertTrue(gate.visible && !gate.recovered)
        assertNull(gate.nextWakeMs())
    }

    @Test
    fun aStageEndedByTheSessionEndingHidesTheCardAtOnceWithoutSayingReconnected() {
        val gate = shown()
        gate.update(null, linkRecovered = false, nowMs = 1_000)
        assertFalse(gate.present)
    }

    private fun shown() = ReconnectCardGate().also {
        it.update(stall, linkRecovered = false, nowMs = 0)
        it.advance(450)
    }
}
