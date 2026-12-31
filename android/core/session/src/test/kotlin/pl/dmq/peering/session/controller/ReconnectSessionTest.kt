@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.ErrorPayload
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.SetVideoEnabled
import pl.dmq.peering.wire.WireJson

class ReconnectSessionTest {
    @Test
    fun aSilentHostIsRedialledAlongTheLadderAndResumesTheChosenSource() = runTest {
        val mac = ScriptedMac()
        val rig = lanRig(mac)
        mac.answersPings = false
        rig.controller.connect()
        settle()
        rig.controller.chooseSource(CaptureSource.Display(7))

        advanceTimeBy(6_000)
        runCurrent()
        assertEquals(1, mac.connections.size)
        advanceTimeBy(300)
        runCurrent()
        assertEquals(SessionPhase.Reconnecting(1), rig.controller.state.value.phase)

        mac.answersPings = true
        advanceTimeBy(500)
        runCurrent()

        assertEquals(2, mac.connections.size)
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
        val resumed = mac.connections[1].phoneFrames.clientHellos().single()
        assertEquals(CaptureSource.Display(7).toJson(), resumed.resumeSource)
    }

    @Test
    fun aSessionWaitingBetweenAttemptsPublishesWhenTheNextOneStartsAndRetryNowStartsItAtOnce() = runTest {
        val mac = ScriptedMac()
        val rig = lanRig(mac)
        rig.controller.connect()
        settle()
        mac.answersPings = false
        rig.reachable = false
        advanceTimeBy(7_000)
        runCurrent()
        val waiting = rig.controller.state.value
        assertTrue(waiting.phase is SessionPhase.Reconnecting)
        val dueAt = waiting.nextAttemptAtSeconds
        assertTrue("a wait is published", dueAt != null)
        assertTrue(waiting.lastFailure != null)

        val before = mac.connections.size
        rig.reachable = true
        mac.answersPings = true
        rig.controller.retryNow()
        runCurrent()

        assertEquals(before + 1, mac.connections.size)
        assertEquals(null, rig.controller.state.value.lastFailure)
    }

    @Test
    fun endingTheSessionDuringAWaitClearsTheCountdown() = runTest {
        val mac = ScriptedMac()
        val rig = lanRig(mac)
        rig.controller.connect()
        settle()
        mac.answersPings = false
        rig.reachable = false
        advanceTimeBy(7_000)
        runCurrent()
        assertTrue(rig.controller.state.value.nextAttemptAtSeconds != null)

        rig.controller.disconnect()
        runCurrent()

        assertEquals(null, rig.controller.state.value.nextAttemptAtSeconds)
    }

    @Test
    fun aConnectionWhoseHandshakeIsStillRunningIsPublishedAsHandshaking() = runTest {
        val mac = ScriptedMac()
        mac.silentOn = MessageKind.ClientHello
        val rig = lanRig(mac)
        rig.controller.connect()
        advanceTimeBy(500)
        runCurrent()
        assertTrue(rig.controller.state.value.handshaking)

        mac.silentOn = null
        rig.controller.disconnect()
        runCurrent()
        assertTrue(!rig.controller.state.value.handshaking)
    }

    @Test
    fun aPicturePausedBeforeAReconnectIsPausedAgainOnTheNewLink() = runTest {
        val mac = ScriptedMac()
        val rig = lanRig(mac)
        rig.controller.connect()
        settle()
        rig.controller.setPictureEnabled(false)
        mac.answersPings = false

        advanceTimeBy(6_300)
        runCurrent()
        mac.answersPings = true
        advanceTimeBy(500)
        runCurrent()

        assertEquals(2, mac.connections.size)
        assertEquals(listOf(SetVideoEnabled(false)), mac.connections[1].phoneFrames.commands().filterIsInstance<SetVideoEnabled>())
        assertEquals(PictureState.Paused, rig.controller.state.value.picture)
    }

    @Test
    fun aPauseAskedForBetweenLinksIsSentOnceOnTheNextLink() = runTest {
        val mac = ScriptedMac()
        val rig = lanRig(mac)
        rig.controller.connect()
        settle()
        mac.answersPings = false
        advanceTimeBy(6_300)
        runCurrent()
        assertEquals(SessionPhase.Reconnecting(1), rig.controller.state.value.phase)

        rig.controller.setPictureEnabled(false)
        mac.answersPings = true
        advanceTimeBy(500)
        runCurrent()

        assertEquals(2, mac.connections.size)
        assertEquals(listOf(SetVideoEnabled(false)), mac.connections[1].phoneFrames.commands().filterIsInstance<SetVideoEnabled>())
        assertEquals(PictureState.Paused, rig.controller.state.value.picture)
    }

    @Test
    fun aHostThatNeverAnswersAgainEndsAsConnectionLostAfterTheLadderIsSpent() = runTest {
        val mac = ScriptedMac()
        val rig = lanRig(mac)
        rig.controller.connect()
        settle()
        mac.answersPings = false
        rig.reachable = false

        advanceTimeBy(130_000)
        runCurrent()

        assertEquals(
            SessionPhase.Failed(SessionFailure.ConnectionLost, canRetry = true),
            rig.controller.state.value.phase,
        )
        assertEquals(SessionRecord.EndReason.CONNECTION_LOST, rig.history.records.single().reason)
    }

    @Test
    fun aConnectionThatComesUpAndGoesSilentThreeTimesInARowIsNotDialledAgain() = runTest {
        val mac = ScriptedMac()
        val rig = lanRig(mac)
        mac.answersPings = false
        rig.controller.connect()

        advanceTimeBy(120_000)
        runCurrent()

        assertEquals(SessionPhase.Failed(SessionFailure.KeepsDropping, canRetry = true), rig.controller.state.value.phase)
        assertEquals(3, mac.connections.size)
        assertEquals(SessionRecord.EndReason.CONNECTION_LOST, rig.history.records.single().reason)

        rig.controller.connect()
        settle()
        assertTrue("the person can still open it again", rig.controller.state.value.phase is SessionPhase.Ready)
        advanceTimeBy(7_000)
        runCurrent()
        assertEquals("and the count starts over", 5, mac.connections.size)
    }

    @Test
    fun aHostThatKeepsClosingTheConnectionIsDialledAgainEachTime() = runTest {
        val mac = ScriptedMac()
        val rig = lanRig(mac)
        rig.controller.connect()
        settle()

        repeat(4) {
            mac.connections.last().hostCloses()
            advanceTimeBy(1_000)
            runCurrent()
        }

        assertEquals(5, mac.connections.size)
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
    }

    @Test
    fun aHostStoppedErrorEndsTheSessionWithoutReconnecting() = runTest {
        val mac = ScriptedMac()
        val rig = lanRig(mac)
        rig.controller.connect()
        settle()

        mac.connections.single().deliver(
            Frame(
                MessageKind.Error,
                WireJson.encodeToString(ErrorPayload.serializer(), ErrorPayload(ErrorPayload.HOST_STOPPED_CODE, "stopped"))
                    .toByteArray(Charsets.UTF_8),
            ),
        )
        runCurrent()
        advanceTimeBy(60_000)
        runCurrent()

        assertEquals(SessionPhase.Ended, rig.controller.state.value.phase)
        assertEquals(1, mac.connections.size)
        assertEquals(SessionRecord.EndReason.HOST_STOPPED, rig.history.records.single().reason)
    }

    private fun TestScope.lanRig(mac: ScriptedMac): ControllerRig = ControllerRig(
        backgroundScope,
        testScheduler,
        ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID),
        mac,
    )

    private suspend fun TestScope.settle() {
        advanceTimeBy(100)
        runCurrent()
    }
}
