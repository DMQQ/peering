import Foundation

extension SharedStore.KnownMac {
    /// What the app last learned about a Mac outside a live session. Offline, not asleep: the relay says only that the Mac is not registered with it, which an asleep, shut down or disconnected Mac all look like.
    nonisolated enum Reported: String, Codable, Hashable, Sendable {
        case online
        case locked
        case offline
    }

    /// Where a report came from, since the relay cannot see a lock screen.
    nonisolated enum ReportSource: Sendable {
        case session
        case relayPresence
    }

    /// The state to store, or nil to keep the stored one. A relay that reaches the Mac says nothing about its lock, so it does not clear Locked.
    nonisolated static func merge(
        stored: Reported?,
        incoming: Reported,
        from source: ReportSource
    ) -> Reported? {
        if source == .relayPresence, incoming == .online, stored == .locked { return nil }
        return stored == incoming ? nil : incoming
    }
}

/// Whether waking a Mac is offered, in the app and in the widget. The packet is a broadcast, and iOS sends none for an app
/// without `com.apple.developer.networking.multicast`. Asked of Apple on 2026-12-30: turn this on together with the entitlement.
nonisolated enum WakeOnLANAccess {
    static let isGranted = false
}

/// What the widget can truthfully say about a Mac: what is open now first, then what the app last stored.
nonisolated enum MacWidgetStatus: Equatable, Sendable {
    case inUse
    case connected
    case locked(Date?)
    case offline(Date?)
    case lastConnected(Date)
    case neverConnected

    init(mac: SharedStore.KnownMac, connectedIDs: Set<String>, activeID: String?) {
        if mac.id == activeID {
            self = .inUse
        } else if connectedIDs.contains(mac.id) {
            self = .connected
        } else if mac.reported == .locked {
            self = .locked(mac.reportedAt)
        } else if mac.reported == .offline {
            self = .offline(mac.reportedAt)
        } else if let date = mac.lastConnected {
            self = .lastConnected(date)
        } else {
            self = .neverConnected
        }
    }

    var isLive: Bool { self == .inUse || self == .connected }

    var date: Date? {
        switch self {
        case .lastConnected(let date): date
        case .locked(let date), .offline(let date): date
        case .inUse, .connected, .neverConnected: nil
        }
    }
}
