import Foundation
import RemoteCore

/// The files the Mac has offered this phone, shown one at a time, oldest first. The phone fetches one only once the person says Save: an offer can be large and arrive over cellular.
public struct FileOfferInbox: Equatable, Sendable {
    /// A Mac dropping a whole folder's worth of files one by one is not a queue anybody reads to the end.
    public static let capacity = 20

    public private(set) var offers: [FileOffer] = []
    /// The offer being fetched, once Save was pressed. Only ever the one shown.
    public private(set) var acceptedID: UUID?

    public init() {}

    public var current: FileOffer? { offers.first }

    public var isCurrentAccepted: Bool {
        acceptedID != nil && acceptedID == current?.id
    }

    /// A repeat of an offer already held is ignored; past ``capacity`` the newest waiting offer gives way, never the one shown.
    public mutating func receive(_ offer: FileOffer) {
        guard !offers.contains(where: { $0.id == offer.id }) else { return }
        offers.append(offer)
        if offers.count > Self.capacity { offers.remove(at: Self.capacity) }
    }

    /// Only the offer on screen can be accepted.
    @discardableResult
    public mutating func accept(_ id: UUID) -> Bool {
        guard current?.id == id else { return false }
        acceptedID = id
        return true
    }

    /// The saved offer, when `slot` is the download fetching it. A saved offer is fetched through the Files browser's slot, so from Save on that download is the offer's: its card reports it, and stopping it from anywhere ends the offer.
    public func offer(fetchedThrough slot: UUID, browser: UUID?) -> FileOffer? {
        guard isCurrentAccepted, slot == browser else { return nil }
        return current
    }

    /// Whether the toast over the app reports download `slot`. A saved offer's download is left to the offer's card, which says the same line, but only while that card can be seen: under a sheet it tells nobody to keep the app open.
    public func toastReports(download slot: UUID, browser: UUID?, cardIsOnScreen: Bool) -> Bool {
        !cardIsOnScreen || offer(fetchedThrough: slot, browser: browser) == nil
    }

    /// Declined, or finished with: the next offer, if any, takes its place.
    public mutating func dismiss(_ id: UUID) {
        offers.removeAll { $0.id == id }
        if acceptedID == id { acceptedID = nil }
    }

    /// The session that made the offers ended, so their paths can no longer be fetched.
    public mutating func clear() {
        offers = []
        acceptedID = nil
    }
}
