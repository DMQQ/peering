@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.testing.FakePinStore
import pl.dmq.peering.wire.ClientHello
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.WireJson

class TakeOverSessionTest {
    private fun TestScope.rig(mac: ScriptedMac = ScriptedMac(), pins: FakePinStore? = null): ControllerRig {
        val target = ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID)
        return if (pins == null) ControllerRig(backgroundScope, testScheduler, target, mac) else ControllerRig(backgroundScope, testScheduler, target, mac, pins)
    }

    private fun TestScope.pass(millis: Long = 100) {
        advanceTimeBy(millis)
        runCurrent()
    }

    private fun ControllerRig.takesOver() = mac.connections.map { connection ->
        val hello = connection.phoneFrames.ofKind(MessageKind.ClientHello).single().payload.decodeToString()
        WireJson.decodeFromString(ClientHello.serializer(), hello).takesOver
    }

    @Test
    fun takingOverIsAskedByOneDialOnly() = runTest {
        val rig = rig()
        rig.controller.connect(takingOver = true)
        pass()

        rig.mac.connections.last().hostCloses()
        pass()
        pass(3_000)

        assertEquals(listOf(true, null), rig.takesOver())
    }

    @Test
    fun aComputerThisPhoneDoesNotKnowIsNotAskedToGiveWay() = runTest {
        val rig = rig(ScriptedMac(alreadyPaired = false), FakePinStore())
        rig.controller.connect(takingOver = true)
        pass()

        assertNull(rig.takesOver().single())
    }
}
