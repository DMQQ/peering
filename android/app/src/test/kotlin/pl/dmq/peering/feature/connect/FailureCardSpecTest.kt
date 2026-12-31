package pl.dmq.peering.feature.connect

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.feature.connect.FailureCardSpec.Message
import pl.dmq.peering.feature.connect.FailureCardSpec.Title
import pl.dmq.peering.session.connection.FailureReason
import pl.dmq.peering.session.controller.ConnectFailureKind
import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.session.history.SessionRecord

class FailureCardSpecTest {
    private fun spec(failure: SessionFailure, path: SessionRecord.Path? = SessionRecord.Path.RELAY, pairingId: String? = null) =
        FailureCardSpec.of(HomeFailure(failure, path, "mac", pairingId))

    private fun handshake(reason: FailureReason) = SessionFailure.Handshake(reason)

    @Test
    fun aComputerInUseOffersTakeOverOnAnyRoute() {
        val card = spec(handshake(FailureReason.AnotherDevice), SessionRecord.Path.LAN)
        assertEquals(FailureCardSpec(Title.InUse, retry = true, takeOver = true), card)
    }

    @Test
    fun aLocalFailureIsPlainWhateverItsCause() {
        assertEquals(FailureCardSpec(Title.CouldNotConnect), spec(handshake(FailureReason.PinMismatch("mac")), SessionRecord.Path.LAN))
    }

    @Test
    fun theRelayNamesWhatItKnows() {
        assertEquals(FailureCardSpec(Title.NotAvailable, Message.NotConnectedToRelay, retry = true), spec(SessionFailure.HostOffline("mac"), null))
        assertEquals(FailureCardSpec(Title.NoMacAnswered, Message.NothingRegistered), spec(SessionFailure.HostOffline("mac"), pairingId = "mac"))
        assertEquals(Title.IdentityChanged, spec(handshake(FailureReason.PinMismatch("mac"))).title)
        assertEquals(Title.WrongMac, spec(handshake(FailureReason.HostIdMismatch("a", "b"))).title)
        assertEquals(Title.UpdateThisApp, spec(handshake(FailureReason.ProtocolMismatch(client = 1, host = 2))).title)
        assertEquals(Title.UpdateTheMac, spec(handshake(FailureReason.ProtocolMismatch(client = 2, host = 1))).title)
    }

    @Test
    fun anyOtherRelayFailureOffersToSearchNearby() {
        assertEquals(FailureCardSpec(Title.RelayUnavailable, Message.RelayDetail, retry = true, searchNearby = true), spec(SessionFailure.ConnectionLost))
    }

    private fun offersRetry(failure: SessionFailure, hostId: String? = "studio", pairingId: String? = null) =
        FailureCardSpec.of(HomeFailure(failure, SessionRecord.Path.LAN, hostId, pairingId)).retry

    @Test
    fun aDialThatMayEndDifferentlyCanBeTriedAgain() {
        val failures = listOf(
            SessionFailure.PictureNeverStarted,
            SessionFailure.ConnectionFailed(ConnectFailureKind.Timeout, null),
            SessionFailure.HostOffline("studio"),
            SessionFailure.ConnectionLost,
            SessionFailure.HostNotFound,
            SessionFailure.RelayRefused("busy", "try later"),
        )
        assertEquals(emptyList<SessionFailure>(), failures.filterNot { offersRetry(it) })
    }

    @Test
    fun aFailureOnlyAnUpdateOrANewPairingCuresOffersNoRetry() {
        val failures = listOf(
            handshake(FailureReason.ProtocolMismatch(client = 20, host = 21)),
            SessionFailure.VersionMismatch,
            handshake(FailureReason.PinMismatch("studio")),
            handshake(FailureReason.NoPinOnFile("studio")),
            handshake(FailureReason.HostIdMismatch("studio", "other")),
        )
        assertEquals(emptyList<SessionFailure>(), failures.filter { offersRetry(it) })
    }

    @Test
    fun aTypedAddressAndAFirstPairingLeaveNoComputerToDialAgain() {
        val timeout = SessionFailure.ConnectionFailed(ConnectFailureKind.Timeout, null)
        assertEquals(false, offersRetry(timeout, hostId = null))
        assertEquals(false, offersRetry(SessionFailure.HostOffline("typed-id"), hostId = "typed-id", pairingId = "typed-id"))
    }
}
