@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.wire.DirectCandidates
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.RelayServerMessage
import pl.dmq.peering.wire.Token
import pl.dmq.peering.wire.WireJson

/** What the tests of a QUIC session that changes path share. */
internal val macLan = PeerAddress("192.168.1.20", 51515)

internal fun TestScope.relayRig(): ControllerRig = ControllerRig(
    backgroundScope,
    testScheduler,
    ConnectTarget.Relay(ScriptedPairingHost.HOST_ID),
    mac = ScriptedMac(declare = { it.copy(acceptsClientCandidates = true) }, quic = true, movable = true),
)

internal suspend fun TestScope.connect(rig: ControllerRig) {
    if (rig.target is ConnectTarget.Relay) rig.grantRoute(token = 1)
    rig.controller.connect()
    settle()
}

internal fun ControllerRig.grantRoute(token: Int) {
    signalling.reply(
        RelayServerMessage.SessionReady(
            controlHost = "control.example",
            controlPort = 4431,
            videoHost = "video.example",
            videoPort = 4500,
            controlToken = Token(ByteArray(16) { 1 }),
            videoToken = Token(ByteArray(16) { token.toByte() }),
        ),
    )
}

/** Past the link's next tick, which publishes what changed. */
internal fun TestScope.publish() {
    advanceTimeBy(300)
    runCurrent()
}

internal val ControllerRig.paths: ScriptedPaths get() = checkNotNull(mac.connections.single().directPaths)

internal suspend fun TestScope.announce(rig: ControllerRig, vararg addresses: PeerAddress) {
    val announced = DirectCandidates(addresses.map { "${it.host}:${it.port}" })
    rig.mac.connections.single().deliver(Frame(MessageKind.DirectCandidates, WireJson.encodeToString(DirectCandidates.serializer(), announced).toByteArray()))
    settle()
}

internal suspend fun TestScope.moveToLan(rig: ControllerRig): ScriptedPaths {
    announce(rig, macLan)
    rig.paths.turn(0.0)
    rig.paths.answers(macLan, 0.1)
    rig.paths.validates(macLan)
    publish()
    return rig.paths
}
