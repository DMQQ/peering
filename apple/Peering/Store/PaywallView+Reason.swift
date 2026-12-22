import PeeringKit
import StoreKit
import SwiftUI

extension PaywallView {
    enum Reason {
        case quotaExhausted
        case upgrade
        case firstSession
        /// Nothing bought and not grandfathered: the app connects to nothing until something is.
        case trial
        case runningLow(remaining: TimeInterval)

        /// A mapping rather than a shared enum: the policy decides, and the words live in this view, which PeeringKit cannot see.
        init(_ reason: SessionOfferPolicy.Reason) {
            switch reason {
            case .firstSession: self = .firstSession
            case .runningLow(let remaining): self = .runningLow(remaining: remaining)
            case .quotaExhausted: self = .quotaExhausted
            }
        }

        var analyticsName: String {
            switch self {
            case .quotaExhausted: "quota_exhausted"
            case .upgrade: "upgrade"
            case .firstSession: "first_session"
            case .trial: "trial"
            case .runningLow: "running_low"
            }
        }

        func title(freeTrialDays: Int?) -> String {
            switch self {
            case .trial:
                guard let freeTrialDays else { return String(localized: "Unlock Peering") }
                return String(localized: "Try Peering free for \(freeTrialDays) days")
            case .quotaExhausted: return String(localized: "Keep going from anywhere")
            case .upgrade: return String(localized: "Connect from anywhere")
            case .firstSession: return String(localized: "Take it with you")
            case .runningLow: return String(localized: "Running low on relay time")
            }
        }

        func detail(for plan: RelayPlan, freeTrialDays: Int?) -> String {
            switch self {
            case .trial:
                return freeTrialDays == nil
                    ? String(localized: "Choose a plan to connect to your Mac.")
                    : String(localized: "Connect to your Mac from anywhere. Cancel any time before the trial ends and you pay nothing.")
            case .quotaExhausted:
                switch plan {
                case .free:
                    return String(localized: "Your free relay time for today is used up. Upgrade to connect from anywhere without limits.")
                case .relay, .pro:
                    // Unreachable as wired (paid plans are never metered), but true rather than blank.
                    return String(localized: "The relay counted this connection against a quota your plan does not have. Try again, and tell us if it keeps happening.")
                }
            case .upgrade:
                return String(localized: "Reaching a Mac away from your own network is metered. Free includes \(RelayPlan.free.allowanceSpelling) a day. Pro removes the limit.")
            case .firstSession:
                let moment = String(localized: "That was your first session. Relay is the part of Peering that reaches your Mac when this device is not on the same network.")
                switch plan {
                case .free:
                    return String(localized: "\(moment) Free includes \(RelayPlan.free.allowanceSpelling) of relay a day. Pro removes the limit.")
                case .relay:
                    return String(localized: "\(moment) You are already subscribed, so there was no meter on this one.")
                case .pro:
                    return String(localized: "\(moment) Your plan already includes unlimited relay, so there is nothing here to buy.")
                }
            case .runningLow(let remaining):
                let left = RelayTime.label(remaining)
                switch plan {
                case .free:
                    return String(localized: "\(left) left today. When it runs out, reaching a Mac on another network stops until the allowance comes back. Pro removes the limit.")
                case .relay, .pro:
                    // Unreachable as wired (no estimate exists for a paid plan), but true rather than blank.
                    return String(localized: "\(left) left of today's relay time.")
                }
            }
        }
    }
}
