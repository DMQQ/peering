@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.wire.SetAudioEnabled

class HostSoundSessionTest {
    private fun TestScope.lanRig(): ControllerRig = ControllerRig(
        backgroundScope,
        testScheduler,
        ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID),
    )

    private fun TestScope.pass(millis: Long = 100) {
        advanceTimeBy(millis)
        runCurrent()
    }

    private fun ControllerRig.soundAsks() = mac.connections.map { connection ->
        connection.phoneFrames.commands().filterIsInstance<SetAudioEnabled>().map { it.enabled }
    }

    @Test
    fun theComputerIsToldOncePerChange() = runTest {
        val rig = lanRig()
        rig.controller.connect()
        pass()

        rig.soundWanted = false
        rig.controller.soundWantedChanged()
        rig.controller.soundWantedChanged()
        pass()

        assertEquals(listOf(listOf(true, false)), rig.soundAsks())
    }

    @Test
    fun aNewConnectionIsToldAgain() = runTest {
        val rig = lanRig()
        rig.soundWanted = false
        rig.controller.connect()
        pass()

        rig.mac.connections.last().hostCloses()
        pass()
        pass(3_000)

        assertEquals(listOf(listOf(false), listOf(false)), rig.soundAsks())
    }
}
