import Foundation

extension Entitlement {
    /// The plan named in copy and in analytics. `nil` while it is not known, which is not the free plan.
    public var plan: RelayPlan? {
        switch standing {
        case .loading, .unconfirmed: return nil
        case .mustBuy, .free: return .free
        case .paid(let plan): return plan.relayPlan
        }
    }

    /// Free for anyone the store has proved nothing for. The relay checks the receipt itself and reads this only when there is none.
    public var planStatedToRelay: RelayPlan { provenPlan?.relayPlan ?? .free }

    public enum RelayLimit: Sendable, Equatable {
        /// Neither limited nor unlimited: a meter drawn while the store loads would flash at a subscriber.
        case unknown
        case unlimited
        case daily(seconds: TimeInterval)
    }

    /// Someone who must buy is metered too: the relay knows nothing of the paywall and gives every client without a receipt the free allowance.
    public var relayLimit: RelayLimit {
        switch standing {
        case .loading, .unconfirmed: return .unknown
        case .mustBuy, .free: return RelayPlan.free.allowanceSeconds.map(RelayLimit.daily) ?? .unlimited
        case .paid: return .unlimited
        }
    }

    /// A relayed picture stops a rung lower for a known unpaid standing only, so a slow store never softens a subscriber's picture.
    public var capsRelayedPicture: Bool {
        if case .daily = relayLimit { return true }
        return false
    }

    /// What is left of today's relay time, or `nil` when nothing is counted down: unlimited, or not known yet.
    /// A count the relay gave is not held against a purchase the store proved: the relay meters a receipt it does not believe, and the answer to that is not a paywall.
    public func relaySecondsRemaining(
        report: RelayRemainingReport?,
        records: [ClientSessionRecord],
        liveRelaySegments: [DateInterval],
        now: Date
    ) -> TimeInterval? {
        guard case .daily(let allowance) = relayLimit else { return nil }
        return RelayAllowance.secondsRemaining(
            allowance: allowance,
            report: report,
            records: records,
            windowStart: RelayAllowance.windowStart(windowNumber: RelayAllowance.windowNumber(at: now)),
            liveRelaySegments: liveRelaySegments,
            now: now
        )
    }

    /// The places the app can put the paywall in front of someone.
    public enum PaywallDoor: Sendable, CaseIterable {
        /// Every dial: tapped, resumed, from a widget or a pairing.
        case connecting
        /// The last page of the first-run tour.
        case tourEnd
        /// The row in Settings, which the person opens themself.
        case settings
        /// The offer made once a session has ended.
        case afterSession
        /// The relay refusing a connection for a spent allowance.
        case relayRefusal
    }

    public enum Paywall: Sendable, Equatable {
        /// Nothing works until something is bought.
        case unlock
        /// The app works and relay time is metered; buying lifts the limit.
        case upgrade
    }

    /// `nil` is "do not show one here". Never anything else for someone who paid or while the store has not answered.
    public func paywall(at door: PaywallDoor) -> Paywall? {
        switch standing {
        case .loading, .paid:
            return nil
        case .unconfirmed:
            // Restore purchases is on the paywall, so the one door a person opens themself stays open.
            return door == .settings ? .upgrade : nil
        case .mustBuy:
            switch door {
            case .connecting, .tourEnd, .settings: return .unlock
            case .afterSession, .relayRefusal: return .upgrade
            }
        case .free:
            switch door {
            case .connecting, .tourEnd: return nil
            case .settings, .afterSession, .relayRefusal: return .upgrade
            }
        }
    }
}
