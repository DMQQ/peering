@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.wire.ClientHello
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.HostSettings
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.SetHostSettings
import pl.dmq.peering.wire.WireJson

class HostSettingsSessionTest {
    private fun TestScope.lanRig(mac: ScriptedMac): ControllerRig = ControllerRig(
        backgroundScope,
        testScheduler,
        ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID),
        mac,
    )

    private fun TestScope.settle() {
        advanceTimeBy(100)
        runCurrent()
    }

    private fun TestScope.waitForTheRedial() {
        advanceTimeBy(3_000)
        runCurrent()
    }

    private val acceptingMac = ScriptedMac(declare = { it.copy(acceptsHostSettings = true) })

    private fun ScriptedMac.patches() = connections.last().phoneFrames.commands().filterIsInstance<SetHostSettings>().map { it.settings }

    private fun ScriptedMac.hello() = connections.last().phoneFrames.ofKind(MessageKind.ClientHello).single()
        .let { WireJson.decodeFromString(ClientHello.serializer(), it.payload.decodeToString()) }

    private fun report(json: String) = Frame(MessageKind.HostSettings, json.toByteArray())

    @Test
    fun theStreamChoicesGoOutOnEveryArrivalAtReady() = runTest {
        val rig = lanRig(acceptingMac)
        rig.controller.connect()
        settle()

        rig.mac.connections.last().hostCloses()
        settle()
        waitForTheRedial()

        assertEquals(2, rig.mac.connections.size)
        for (connection in rig.mac.connections) {
            assertEquals(
                listOf(SetHostSettings(HostSettings(captureResolution = "full"))),
                connection.phoneFrames.commands().filterIsInstance<SetHostSettings>(),
            )
        }
    }

    @Test
    fun aChangeIsShownAtOnceSentAndRememberedForTheNextSession() = runTest {
        val rig = lanRig(acceptingMac)
        rig.controller.connect()
        settle()
        rig.mac.connections.last().deliver(report("""{"captureFrameRate":60,"keepRunningWithLidClosed":false}"""))
        settle()

        rig.controller.changeHostSettings(HostSettings(captureFrameRate = 30, keepRunningWithLidClosed = true))
        settle()

        assertEquals(HostSettings(captureFrameRate = 30, keepRunningWithLidClosed = false), rig.controller.state.value.hostSettings)
        assertEquals(HostSettings(captureFrameRate = 30, keepRunningWithLidClosed = true), rig.mac.patches().last())
        rig.mac.connections.last().hostCloses()
        settle()
        waitForTheRedial()
        assertEquals(HostSettings(captureResolution = "full", captureFrameRate = 30), rig.mac.patches().single())
    }

    @Test
    fun refreshingSendsAnEmptyPatch() = runTest {
        val rig = lanRig(acceptingMac)
        rig.controller.connect()
        settle()

        rig.controller.refreshHostSettings()
        settle()

        assertEquals(HostSettings(), rig.mac.patches().last())
    }

    @Test
    fun aHostThatDoesNotAcceptSettingsIsSentNone() = runTest {
        val rig = lanRig(ScriptedMac())
        rig.controller.connect()
        settle()

        rig.controller.changeHostSettings(HostSettings(captureFrameRate = 30))
        rig.controller.refreshHostSettings()
        settle()

        assertEquals(emptyList<HostSettings>(), rig.mac.patches())
    }

    @Test
    fun anUnreadableReportIsDroppedAndTheSessionGoesOn() = runTest {
        val rig = lanRig(acceptingMac)
        rig.controller.connect()
        settle()

        rig.mac.connections.last().deliver(report("not json"))
        settle()

        assertNull(rig.controller.state.value.hostSettings)
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
    }

    @Test
    fun theHelloAsksForReportsOnlyWhereThePhoneCanReadThem() = runTest {
        val overTls = lanRig(ScriptedMac())
        val overQuic = lanRig(ScriptedMac(quic = true))
        overTls.controller.connect()
        overQuic.controller.connect()
        settle()

        assertEquals(true, overTls.mac.hello().readsHostSettings)
        assertNull(overQuic.mac.hello().readsHostSettings)
    }
}
