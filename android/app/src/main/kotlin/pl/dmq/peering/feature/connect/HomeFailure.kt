package pl.dmq.peering.feature.connect

import pl.dmq.peering.session.connection.FailureReason
import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.session.history.SessionRecord

/** A connection that failed, as the home screen tells it. [pairingId] is set when a first pairing was being tried. */
data class HomeFailure(
    val failure: SessionFailure,
    val path: SessionRecord.Path?,
    val hostId: String?,
    val pairingId: String? = null,
)

/** The failure card's title, whether its own sentence replaces the failure's, and the buttons it offers. */
data class FailureCardSpec(val title: Title, val message: Message = Message.Detail, val takeOver: Boolean = false, val searchNearby: Boolean = false) {
    enum class Title { InUse, CouldNotConnect, NoMacAnswered, NotAvailable, IdentityChanged, WrongMac, UpdateThisApp, UpdateTheMac, RelayUnavailable }

    enum class Message { Detail, NothingRegistered, NotConnectedToRelay, AppOutdated, MacOutdated, RelayDetail }

    companion object {
        fun of(failure: HomeFailure): FailureCardSpec {
            val reason = (failure.failure as? SessionFailure.Handshake)?.reason
            if (reason == FailureReason.AnotherDevice) return FailureCardSpec(Title.InUse, takeOver = true)
            if (reason == FailureReason.PinsUnreadable) return FailureCardSpec(Title.CouldNotConnect)
            val overRelay = failure.path == SessionRecord.Path.RELAY || failure.failure is SessionFailure.HostOffline
            if (!overRelay) return FailureCardSpec(Title.CouldNotConnect)
            return relayed(failure, reason)
        }

        private fun relayed(failure: HomeFailure, reason: FailureReason?): FailureCardSpec = when {
            failure.failure is SessionFailure.HostOffline -> notRegistered(failure.pairingId)
            reason is FailureReason.PinMismatch || reason is FailureReason.NoPinOnFile -> FailureCardSpec(Title.IdentityChanged)
            reason is FailureReason.HostIdMismatch -> FailureCardSpec(Title.WrongMac)
            reason is FailureReason.ProtocolMismatch && reason.host > reason.client ->
                FailureCardSpec(Title.UpdateThisApp, Message.AppOutdated)
            reason is FailureReason.ProtocolMismatch -> FailureCardSpec(Title.UpdateTheMac, Message.MacOutdated)
            else -> FailureCardSpec(Title.RelayUnavailable, Message.RelayDetail, searchNearby = true)
        }

        private fun notRegistered(pairingId: String?): FailureCardSpec =
            if (pairingId != null) FailureCardSpec(Title.NoMacAnswered, Message.NothingRegistered)
            else FailureCardSpec(Title.NotAvailable, Message.NotConnectedToRelay)
    }
}
