package pl.dmq.peering.session.connection

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.testing.FakePinStore
import pl.dmq.peering.session.testing.FixedRandom
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind

class PairingRefusalTest {
    private val reason = "Another device is pairing with this Mac right now. Try again in a minute."

    private fun machine() = ClientStateMachine(
        ClientConfig(HostFrames.CLIENT_ID, "Phone", null, HostFrames.hostKey),
        FakePinStore(),
        FixedRandom(1),
    )

    @Test
    fun aRefusalInPlaceOfTheCommitmentShowsTheHostsReason() {
        val machine = machine()
        machine.start()
        machine.onFrame(HostFrames.serverHello())

        val actions = machine.onFrame(HostFrames.pairResult(accepted = false, reason = reason))

        assertEquals(listOf(ClientAction.Failed(FailureReason.PairingRefused(reason))), actions)
        assertEquals(ClientHandshakeState.Failed, machine.state)
    }

    @Test
    fun aRefusalInPlaceOfTheRevealShowsTheHostsReason() {
        val machine = machine()
        machine.start()
        machine.onFrame(HostFrames.serverHello())
        machine.onFrame(HostFrames.commit())

        val actions = machine.onFrame(HostFrames.pairResult(accepted = false, reason = reason))

        assertEquals(listOf(ClientAction.Failed(FailureReason.PairingRefused(reason))), actions)
    }

    @Test
    fun anAcceptedResultOrAnyOtherFrameStillReadsAsUnexpected() {
        val machine = machine()
        machine.start()
        machine.onFrame(HostFrames.serverHello())

        val actions = machine.onFrame(HostFrames.pairResult(accepted = true))

        assertEquals(listOf(ClientAction.Failed(FailureReason.UnexpectedFrame(MessageKind.PairResult, "pairCommit"))), actions)
    }

    @Test
    fun aComputerBusyWithAnotherPhoneIsNamedAsSuch() {
        val machine = machine()
        machine.start()
        val refusal = Frame(MessageKind.Error, """{"code":"anotherDevice","message":"Another device is using this Mac."}""".toByteArray())

        assertEquals(listOf(ClientAction.Failed(FailureReason.AnotherDevice)), machine.onFrame(refusal))
    }
}
