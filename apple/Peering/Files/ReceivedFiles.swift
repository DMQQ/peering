import Foundation
import Observation
import PeeringKit
import RemoteCore

/// The files the Mac has offered, for the card that shows them. The queue's rules are ``FileOfferInbox``'s; this only makes them observable. Changed through the ``SessionModel`` methods that also start and finish the downloads.
@Observable
@MainActor
final class ReceivedFiles {
    private(set) var inbox = FileOfferInbox()

    var current: FileOffer? { inbox.current }
    var isCurrentAccepted: Bool { inbox.isCurrentAccepted }

    func receive(_ offer: FileOffer) { inbox.receive(offer) }

    func accept(_ id: UUID) -> Bool { inbox.accept(id) }

    func dismiss(_ id: UUID) { inbox.dismiss(id) }

    func clear() { inbox.clear() }
}
