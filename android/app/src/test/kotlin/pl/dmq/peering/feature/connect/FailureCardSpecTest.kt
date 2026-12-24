package pl.dmq.peering.feature.connect

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.feature.connect.FailureCardSpec.Message
import pl.dmq.peering.feature.connect.FailureCardSpec.Title
import pl.dmq.peering.session.connection.FailureReason
import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.session.history.SessionRecord

class FailureCardSpecTest {
    private fun spec(failure: SessionFailure, path: SessionRecord.Path? = SessionRecord.Path.RELAY, pairingId: String? = null) =
        FailureCardSpec.of(HomeFailure(failure, path, "mac", pairingId))

    private fun handshake(reason: FailureReason) = SessionFailure.Handshake(reason)

    @Test
    fun aComputerInUseOffersTakeOverOnAnyRoute() {
        val card = spec(handshake(FailureReason.AnotherDevice), SessionRecord.Path.LAN)
        assertEquals(FailureCardSpec(Title.InUse, takeOver = true), card)
    }

    @Test
    fun aLocalFailureIsPlainWhateverItsCause() {
        assertEquals(FailureCardSpec(Title.CouldNotConnect), spec(handshake(FailureReason.PinMismatch("mac")), SessionRecord.Path.LAN))
    }

    @Test
    fun theRelayNamesWhatItKnows() {
        assertEquals(FailureCardSpec(Title.NotAvailable, Message.NotConnectedToRelay), spec(SessionFailure.HostOffline("mac"), null))
        assertEquals(FailureCardSpec(Title.NoMacAnswered, Message.NothingRegistered), spec(SessionFailure.HostOffline("mac"), pairingId = "mac"))
        assertEquals(Title.IdentityChanged, spec(handshake(FailureReason.PinMismatch("mac"))).title)
        assertEquals(Title.WrongMac, spec(handshake(FailureReason.HostIdMismatch("a", "b"))).title)
        assertEquals(Title.UpdateThisApp, spec(handshake(FailureReason.ProtocolMismatch(client = 1, host = 2))).title)
        assertEquals(Title.UpdateTheMac, spec(handshake(FailureReason.ProtocolMismatch(client = 2, host = 1))).title)
    }

    @Test
    fun anyOtherRelayFailureOffersToSearchNearby() {
        assertEquals(FailureCardSpec(Title.RelayUnavailable, Message.RelayDetail, searchNearby = true), spec(SessionFailure.ConnectionLost))
    }
}
