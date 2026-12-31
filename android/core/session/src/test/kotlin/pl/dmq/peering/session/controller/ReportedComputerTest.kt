@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.wire.ServerHello

class ReportedComputerTest {
    private suspend fun TestScope.readyWith(declare: (ServerHello) -> ServerHello): SessionPhase.Ready {
        val rig = ControllerRig(backgroundScope, testScheduler, ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID), ScriptedMac(declare = declare))
        rig.controller.connect()
        advanceTimeBy(5_000)
        runCurrent()
        return rig.controller.state.value.phase as SessionPhase.Ready
    }

    @Test
    fun aReadySessionSaysWhichComputerAnswered() = runTest {
        val imac = readyWith { it.copy(hostModel = "iMac19,1") }
        assertEquals("iMac19,1" to false, imac.model to imac.isWindows)
    }

    @Test
    fun aWindowsHostIsKnownAsOneWithoutAModel() = runTest {
        val pc = readyWith { it.copy(hostPlatform = "windows") }
        assertEquals(null to true, pc.model to pc.isWindows)
    }
}
