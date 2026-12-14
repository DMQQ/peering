package pl.dmq.peering.ui.wiring

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.feature.pairing.PairingPhase
import pl.dmq.peering.session.connection.FailureReason
import pl.dmq.peering.session.controller.ConnectFailureKind
import pl.dmq.peering.session.controller.PairingCodeError
import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.history.SessionRecord

class PairingPhasesTest {
    @Test
    fun theCodeWaitingToBeTypedIsEnteringCodeWithoutTheCode() {
        assertEquals(
            PairingPhase.EnteringCode(2, PairingCodeError.WrongCode),
            SessionPhase.EnteringPairingCode(2, PairingCodeError.WrongCode).toPairingPhase(),
        )
    }

    @Test
    fun aSessionThatIsStillConnectingIsWaiting() {
        assertEquals(PairingPhase.Waiting, SessionPhase.Connecting(SessionRecord.Path.LAN).toPairingPhase())
        assertEquals(PairingPhase.Waiting, SessionPhase.Idle.toPairingPhase())
    }

    @Test
    fun aSessionThatEndedOrIsReconnectingNeverReadsAsAPairingInProgress() {
        val closed = PairingPhase.ConnectionFailed(ConnectFailureKind.Closed, null)

        assertEquals(closed, SessionPhase.Ended.toPairingPhase())
        assertEquals(closed, SessionPhase.Reconnecting(1).toPairingPhase())
    }

    @Test
    fun aReadySessionIsADonePairing() {
        val ready = SessionPhase.Ready("Studio", emptySet(), SessionRecord.Path.LAN)

        assertEquals(PairingPhase.Done, ready.toPairingPhase())
    }

    @Test
    fun aHandshakeFailureKeepsItsOwnReason() {
        val reason = FailureReason.PinMismatch("host")
        val failed = SessionPhase.Failed(SessionFailure.Handshake(reason), canRetry = false)

        assertEquals(PairingPhase.Failed(reason), failed.toPairingPhase())
    }

    @Test
    fun aFailureOutsideTheHandshakeReadsAsTheMacNotBeingReached() {
        assertEquals(FailureReason.Unreachable, SessionFailure.ConnectionFailed(ConnectFailureKind.Unreachable, null).toFailureReason())
        assertEquals(FailureReason.Unreachable, SessionFailure.HostNotFound.toFailureReason())
        assertEquals(FailureReason.Unreachable, SessionFailure.MalformedFrame.toFailureReason())
    }

    @Test
    fun theConnectedHostIsKnownOnlyWhileTheSessionIsOnIt() {
        assertEquals("host", connectedHostId(SessionPhase.Ready("Studio", emptySet(), SessionRecord.Path.RELAY), "host"))
        assertEquals("host", connectedHostId(SessionPhase.Reconnecting(2), "host"))
        assertEquals(null, connectedHostId(SessionPhase.Connecting(SessionRecord.Path.RELAY), "host"))
        assertEquals(null, connectedHostId(SessionPhase.Ended, "host"))
    }

    @Test
    fun aConnectionFailureKeepsItsKindAndCause() {
        val failed = SessionPhase.Failed(SessionFailure.ConnectionFailed(ConnectFailureKind.TlsFailed, "SSLHandshakeException: x"), canRetry = true)

        assertEquals(PairingPhase.ConnectionFailed(ConnectFailureKind.TlsFailed, "SSLHandshakeException: x"), failed.toPairingPhase())
    }
}

class OpenSessionTest {
    @org.junit.Test
    fun `connecting and reconnecting sessions are open and failed or ended ones are not`() {
        org.junit.Assert.assertTrue(isOpenSession(pl.dmq.peering.session.controller.SessionPhase.Connecting(pl.dmq.peering.session.history.SessionRecord.Path.LAN)))
        org.junit.Assert.assertTrue(isOpenSession(pl.dmq.peering.session.controller.SessionPhase.Reconnecting(1)))
        org.junit.Assert.assertFalse(isOpenSession(pl.dmq.peering.session.controller.SessionPhase.Idle))
        org.junit.Assert.assertFalse(isOpenSession(pl.dmq.peering.session.controller.SessionPhase.Ended))
    }
}
