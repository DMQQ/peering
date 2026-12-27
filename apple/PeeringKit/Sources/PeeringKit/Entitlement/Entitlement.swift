import Foundation

/// What this person may do, worked out in one place from what the App Store and the install record say.
/// Every screen asks this value, so no two of them can disagree about who paid. The answers are in `Entitlement+Answers.swift`.
public struct Entitlement: Sendable, Equatable {
    /// The plans that are bought, cheapest first: where two are held, the later one wins.
    public enum PaidPlan: String, Sendable, CaseIterable {
        case relay
        case pro

        public var relayPlan: RelayPlan {
            switch self {
            case .relay: return .relay
            case .pro: return .pro
            }
        }
    }

    /// What the App Store says this Apple Account holds.
    public enum StoreReading: Sendable, Equatable {
        /// It has not answered yet.
        case loading
        /// It answered with a purchase this build cannot confirm: one that failed verification on the device, or a product it does not know.
        case unconfirmed
        case nothingBought
        case bought(PaidPlan, ownsLifetime: Bool)
    }

    /// Whether this install had the app while it was free, which lets it connect without buying.
    public enum InstallReading: Sendable, Equatable {
        case loading
        case predatesPaywall
        case arrivedAfterPaywall
        /// The App Store could not say which build was downloaded first.
        case lookupFailed
    }

    public enum Standing: Sendable, Equatable {
        /// An answer is still on its way. Not free and not owing: nothing is locked and nothing is sold.
        case loading
        /// The store answered and the answer cannot be trusted either way.
        case unconfirmed
        /// Nothing bought and no earlier install: the app connects to nothing until something is.
        case mustBuy
        /// Nothing bought, but the app was here while it was free: everything works and relay time is metered.
        case free
        case paid(PaidPlan)
    }

    public let standing: Standing
    /// What the App Store proved, which is all the relay is told. A developer override changes ``standing`` and never this.
    public let provenPlan: PaidPlan?
    public let ownsLifetime: Bool

    /// - Parameter planOverride: a plan picked by hand in a debug build, taken before anything the store says. Free there means "show me the paywall".
    public init(store: StoreReading, install: InstallReading, planOverride: RelayPlan? = nil) {
        if case .bought(let plan, let ownsLifetime) = store {
            provenPlan = plan
            self.ownsLifetime = ownsLifetime
        } else {
            provenPlan = nil
            ownsLifetime = false
        }
        if let planOverride {
            standing = PaidPlan(rawValue: planOverride.rawValue).map(Standing.paid) ?? .mustBuy
        } else {
            standing = Self.standing(store: store, install: install)
        }
    }

    private static func standing(store: StoreReading, install: InstallReading) -> Standing {
        switch store {
        case .loading: return .loading
        case .unconfirmed: return .unconfirmed
        case .bought(let plan, _): return .paid(plan)
        case .nothingBought:
            switch install {
            case .loading: return .loading
            case .predatesPaywall: return .free
            // A failed lookup proves nothing, so it grandfathers nobody: a launch with no network would otherwise be a way past the paywall.
            case .arrivedAfterPaywall, .lookupFailed: return .mustBuy
            }
        }
    }
}
