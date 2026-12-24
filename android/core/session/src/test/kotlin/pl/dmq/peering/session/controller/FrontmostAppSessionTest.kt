@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.wire.ClientHello
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.FrontmostApp
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.WireJson

class FrontmostAppSessionTest {
    @Test
    fun theLatestReportIsKeptAndTheHelloAsksForIt() = runTest {
        val rig = ControllerRig(backgroundScope, testScheduler, ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID))
        rig.controller.connect()
        advanceTimeBy(100)
        runCurrent()
        val connection = rig.mac.connections.single()

        for (json in listOf("""{"name":"Safari","bundleIdentifier":"com.apple.Safari","windowTitle":"Bank"}""", """{"name":"Finder"}""")) {
            connection.deliver(Frame(MessageKind.FrontmostApp, json.toByteArray()))
        }
        advanceTimeBy(1_000)
        runCurrent()

        val hello = connection.phoneFrames.ofKind(MessageKind.ClientHello).single().payload.decodeToString()
        assertEquals(true, WireJson.decodeFromString(ClientHello.serializer(), hello).supportsFrontmostApp)
        assertEquals(FrontmostApp(name = "Finder"), rig.controller.state.value.frontmostApp)
    }

    @Test
    fun theWindowTitleStaysOutOfAnythingPrinted() {
        assertFalse(FrontmostApp("Safari", "com.apple.Safari", "Bank statement").toString().contains("Bank"))
    }
}
