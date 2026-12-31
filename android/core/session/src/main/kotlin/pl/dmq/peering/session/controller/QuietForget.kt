package pl.dmq.peering.session.controller

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.cancelChildren
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withTimeoutOrNull
import pl.dmq.peering.session.connection.ClientConfig
import pl.dmq.peering.session.history.ByteTally
import pl.dmq.peering.session.ports.ControlTransport
import pl.dmq.peering.session.ports.DeviceIdentity
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.ports.Random
import pl.dmq.peering.session.ports.SessionLog
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds

/**
 * A connection whose only job is to tell a host to forget this phone: no picture, no wallpaper, no settings, and nothing
 * about it is reported as a session. The host's pin is gone by then, so the key it was pinned with is handed in.
 */
class QuietForget(
    private val identity: DeviceIdentity,
    private val random: Random,
    private val control: ControlConnector,
    private val log: SessionLog = SessionLog.None,
    private val clientName: () -> String,
) {
    /** Whether the host was told. False too for one that wants a code compared, which nobody is there to do. */
    suspend fun tell(hostId: String, hostKey: ByteArray, address: PeerAddress, timeout: Duration = TIMEOUT): Boolean = try {
        withTimeoutOrNull(timeout) {
            val transport = control.open(ControlRoute.Direct(address))
            try {
                converse(transport, hostId, hostKey)
            } finally {
                transport.close()
            }
        } ?: false
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (failure: Exception) {
        log.log("a forgotten computer could not be told: ${ConnectFailureKind.describe(failure)}")
        false
    }

    private suspend fun converse(transport: ControlTransport, hostId: String, hostKey: ByteArray): Boolean = coroutineScope {
        val serverKey = transport.peerPublicKey() ?: return@coroutineScope false
        val tally = ByteTally()
        val frames = ReaderLoop.inbound()
        val proof = HostProof(transport::frameJudged)
        val writer = WriterLoop(transport, tally)
        val ended = CompletableDeferred<LinkEnd>()
        launchLinkTask(ended, log::log) { writer.run() }
        launchLinkTask(ended, log::log) { ReaderLoop(transport.received, frames, tally, proof) {}.run() }
        val shaking = SessionHandshake(
            config = ClientConfig(identity.clientId, clientName(), hostId, serverKey, clientPlatform = CLIENT_PLATFORM),
            pins = SinglePin(hostId, hostKey),
            random = random,
            frames = frames,
            pairingSecret = null,
            sendFrame = writer::enqueue,
            onJudged = proof::judged,
            awaitDecision = { PairingDecision(accepted = false, secret = null) },
        )
        val outcome = shaking.run()
        val told = outcome is HandshakeOutcome.Ready && ForgetRequest.send(outcome.hello, writer)
        if (!told) writer.flush()
        coroutineContext.cancelChildren()
        told
    }

    private companion object {
        val TIMEOUT = 10.seconds
    }
}
