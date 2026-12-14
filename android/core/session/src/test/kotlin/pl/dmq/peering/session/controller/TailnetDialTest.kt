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
import pl.dmq.peering.session.ports.PeerAddress

class TailnetDialTest {
    private val tailnet = ControllerRig.LAN_ADDRESS
    private val hotspot = PeerAddress("172.20.10.2", 51515)

    @Test
    fun aTailnetAddressConnectsWithNoRelayTimeAndIsRemembered() = runTest {
        val rig = rig(tailnet = tailnet, relayAllowed = false, nobodyDiscovered = true)
        rig.controller.connect()
        settle()

        assertEquals(listOf<ControlRoute>(ControlRoute.Direct(tailnet)), rig.controlRoutes)
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
        assertEquals(tailnet, rig.reachedOnTailnet[ScriptedPairingHost.HOST_ID])
        assertTrue(rig.signalling.sent.isEmpty())
    }

    @Test
    fun aTailnetDialIsNotHeldBackByTheDiscoveryGrace() = runTest {
        val rig = rig(tailnet = tailnet, relayAllowed = true, nobodyDiscovered = true)
        rig.controller.connect()
        advanceTimeBy(500)
        runCurrent()

        assertEquals(ControlRoute.Direct(tailnet), rig.controlRoutes.first())
        assertTrue(rig.controller.state.value.phase is SessionPhase.Ready)
    }

    @Test
    fun aDeadTailnetAddressMovesToTheRelayAfterItsHeadStart() = runTest {
        val rig = rig(tailnet = tailnet, relayAllowed = true, nobodyDiscovered = true)
        rig.refusing += tailnet
        rig.refusing += tailnet.copy(port = 51515)
        rig.signalling.grantSession()
        rig.controller.connect()
        settle()

        assertTrue(rig.controlRoutes.last() is ControlRoute.Relayed)
        assertEquals(SessionRecord.Path.RELAY, (rig.controller.state.value.phase as SessionPhase.Ready).path)
        assertTrue(rig.reachedOnTailnet.isEmpty())
    }

    @Test
    fun onThePhonesOwnHotspotTheHotspotAddressIsDialledNotTailscale() = runTest {
        val rig = rig(hotspot = ControllerRig.LAN_ADDRESS, tailnet = hotspot, relayAllowed = true, nobodyDiscovered = true, onLocalNetwork = false)
        rig.controller.connect()
        settle()

        assertEquals(ControlRoute.Direct(ControllerRig.LAN_ADDRESS), rig.controlRoutes.first())
        assertTrue(rig.reachedOnTailnet.isEmpty())
    }

    private fun TestScope.rig(
        tailnet: PeerAddress? = null,
        hotspot: PeerAddress? = null,
        relayAllowed: Boolean,
        nobodyDiscovered: Boolean,
        onLocalNetwork: Boolean = true,
    ) = ControllerRig(
        backgroundScope,
        testScheduler,
        ConnectTarget.Paired(
            ScriptedPairingHost.HOST_ID,
            discovered = null,
            remembered = null,
            relayAllowed = relayAllowed,
            hotspot = hotspot,
            tailnet = tailnet,
            phoneOnLocalNetwork = onLocalNetwork,
        ),
        nobodyDiscovered = nobodyDiscovered,
    )

    private suspend fun TestScope.settle() {
        advanceTimeBy(4_000)
        runCurrent()
    }

    @Test
    fun aRedialAfterTheNetworkChangedUsesWhatThePhoneKnowsThenNotWhatTheSessionBeganWith() = runTest {
        val mac = ScriptedMac()
        val rig = ControllerRig(
            backgroundScope,
            testScheduler,
            ConnectTarget.Paired(ScriptedPairingHost.HOST_ID, discovered = ControllerRig.LAN_ADDRESS, remembered = null, relayAllowed = false),
            mac,
            nobodyDiscovered = true,
        )
        rig.controller.connect()
        settle()
        assertEquals(listOf<ControlRoute>(ControlRoute.Direct(ControllerRig.LAN_ADDRESS)), rig.controlRoutes)

        val onCellular = ConnectTarget.Paired(
            ScriptedPairingHost.HOST_ID, discovered = null, remembered = null, relayAllowed = false,
            tailnet = hotspot, phoneOnLocalNetwork = false,
        )
        rig.targetNow = { onCellular }
        mac.answersPings = false
        advanceTimeBy(14_000)
        runCurrent()

        assertTrue(rig.controlRoutes.size >= 2)
        assertEquals(ControlRoute.Direct(hotspot), rig.controlRoutes[1])
    }

    @Test
    fun anAnnouncementTheMacSendsReachesThePortsAndItsVersionsReachTheState() = runTest {
        val mac = ScriptedMac(declare = { it.copy(hostAppVersion = "1.4.2", hostAppBuild = "88", hostSystemVersion = "26.1") })
        val rig = ControllerRig(
            backgroundScope,
            testScheduler,
            ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID),
            mac,
        )
        rig.controller.connect()
        settle()

        mac.connections.single().deliver(pl.dmq.peering.wire.Frame(pl.dmq.peering.wire.MessageKind.DirectCandidates, """{"addresses":["100.64.0.7:51515"]}""".toByteArray()))
        runCurrent()

        assertEquals(listOf("100.64.0.7:51515"), rig.announced[ScriptedPairingHost.HOST_ID])
        assertEquals(HostVersions("1.4.2", "88", "26.1"), rig.controller.state.value.hostVersions)
    }
}
