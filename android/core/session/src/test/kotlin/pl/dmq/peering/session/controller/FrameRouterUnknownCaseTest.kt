@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.clipboard.ClipboardContent
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.wire.AgentEvent
import pl.dmq.peering.wire.AgentSessionInfo
import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.FrontmostApp
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.WireJson

class FrameRouterUnknownCaseTest {
    @Test
    fun anUnknownAgentTerminalOrPreviewCaseLeavesTheSessionUpAndLaterEventsStillLand() = runTest {
        val mac = ScriptedMac()
        val rig = ControllerRig(
            backgroundScope,
            testScheduler,
            ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID),
            mac,
        )
        rig.controller.connect()
        settle()
        val connection = mac.connections.single()

        connection.deliver(Frame(MessageKind.AgentEvent, """{"someFutureCase":{"_0":"x"}}""".toByteArray()))
        connection.deliver(Frame(MessageKind.TerminalEvent, """{"someFutureCase":{"_0":"x"}}""".toByteArray()))
        connection.deliver(Frame(MessageKind.PreviewEvent, """{"someFutureCase":{"_0":"x"}}""".toByteArray()))
        connection.deliver(Frame(MessageKind.AgentEvent, AgentEvent.Snapshot(listOf(SESSION)).toJson().toByteArray()))
        settle()

        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
        assertEquals(1, mac.connections.size)
        assertEquals(listOf(SESSION.id), checkNotNull(rig.controller.agentChat).state.value.sessions.map { it.id })
    }

    @Test
    fun aFrameKindThisBuildHasNoNameForLeavesTheFramesEitherSideDeliveredAndTheSessionReady() = runTest {
        val (rig, connection) = readySession()

        connection.deliver(Frame(MessageKind.FrontmostApp, """{"name":"Safari"}""".toByteArray()))
        connection.deliverBytes(byteArrayOf(0, 0, 0, 3, 0x7E, 1, 2))
        connection.deliver(Frame(MessageKind.AgentEvent, AgentEvent.Snapshot(listOf(SESSION)).toJson().toByteArray()))
        settle()
        advanceTimeBy(PUBLISH_MILLIS)
        runCurrent()

        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
        assertEquals(1, rig.mac.connections.size)
        assertEquals(FrontmostApp(name = "Safari"), rig.controller.state.value.frontmostApp)
        assertEquals(listOf(SESSION.id), checkNotNull(rig.controller.agentChat).state.value.sessions.map { it.id })
    }

    @Test
    fun aSessionInAStateThisBuildHasNoNameForIsLeftOutOfTheSnapshotAndTheOthersArrive() = runTest {
        val (rig, connection) = readySession()
        val known = WireJson.encodeToString(AgentSessionInfo.serializer(), SESSION)
        val unknown = known.replace("\"session-1\"", "\"session-2\"").replace("\"idle\"", "\"dreaming\"")

        connection.deliver(Frame(MessageKind.AgentEvent, """{"snapshot":{"_0":[$unknown,$known]}}""".toByteArray()))
        settle()

        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
        assertEquals(listOf(SESSION.id), checkNotNull(rig.controller.agentChat).state.value.sessions.map { it.id })
    }

    @Test
    fun aClipboardOfAKindThisBuildHasNoNameForIsIgnoredAndTheNextOneArrives() = runTest {
        val (rig, connection) = readySession()

        connection.deliver(Frame(MessageKind.ClipboardContent, """{"kind":"file","text":"a.txt"}""".toByteArray()))
        settle()
        advanceTimeBy(PUBLISH_MILLIS)
        runCurrent()
        assertNull(rig.controller.state.value.hostClipboard)
        assertTrue(rig.controller.clipboardHistory.entries.value.isEmpty())

        connection.deliver(Frame(MessageKind.ClipboardContent, """{"kind":"text","text":"next"}""".toByteArray()))
        settle()
        advanceTimeBy(PUBLISH_MILLIS)
        runCurrent()
        assertEquals(ClipboardContent.Text("next"), rig.controller.state.value.hostClipboard)
    }

    @Test
    fun thePhoneTellsTheHostThatItSkipsWhatItHasNoNameFor() = runTest {
        val (_, connection) = readySession()

        assertEquals(listOf<Boolean?>(true), connection.phoneFrames.clientHellos().map { it.skipsUnknownMessages })
    }

    @Test
    fun theHostsWordThatItSkipsIsReadFromItsHelloAndIsNoUntilThen() = runTest {
        val silent = ControllerRig(backgroundScope, testScheduler, ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID))
        assertFalse(silent.controller.peerSkipsUnknownMessages)
        silent.controller.connect()
        settle()
        assertFalse(silent.controller.peerSkipsUnknownMessages)

        val (saying, _) = readySession(ScriptedMac(declare = { it.copy(skipsUnknownMessages = true) }))
        assertTrue(saying.controller.peerSkipsUnknownMessages)

        val (denying, _) = readySession(ScriptedMac(declare = { it.copy(skipsUnknownMessages = false) }))
        assertFalse(denying.controller.peerSkipsUnknownMessages)
    }

    private suspend fun TestScope.readySession(mac: ScriptedMac = ScriptedMac()): Pair<ControllerRig, ScriptedMac.MacConnection> {
        val rig = ControllerRig(backgroundScope, testScheduler, ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID), mac)
        rig.controller.connect()
        settle()
        return rig to mac.connections.single()
    }

    private suspend fun TestScope.settle() {
        advanceTimeBy(100)
        runCurrent()
    }

    private companion object {
        /** The link publishes its state on its quarter-second tick. */
        const val PUBLISH_MILLIS = 300L

        val SESSION = AgentSessionInfo(
            id = "session-1",
            agentID = "claude",
            title = "Refactor",
            directory = "/Users/me/app",
            state = AgentSessionState.IDLE,
            lastIndex = 0,
            createdAt = 0.0,
        )
    }
}
