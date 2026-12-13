/// What happened to one send from the Mac, for the menu bar to say. Offers go out only for ``sent``.
public enum FileSendOutcome: Equatable, Sendable {
    case sent(names: [String], phoneName: String, refusals: [FileSendPlan.Refusal])
    /// Nothing was sent: there is nobody to send to.
    case noPhone
    /// Nothing was sent: the phone's build would fail on the offer.
    case phoneNeedsUpdate(phoneName: String)
    /// A phone was ready but every item was refused.
    case refused([FileSendPlan.Refusal])

    public init(availability: FileSendAvailability, plan: FileSendPlan) {
        let phoneName: String
        switch availability {
        case .noPhone:
            self = .noPhone
            return
        case .phoneNeedsUpdate(let name):
            self = .phoneNeedsUpdate(phoneName: name)
            return
        case .ready(let name):
            phoneName = name
        }
        guard !plan.offers.isEmpty else {
            self = .refused(plan.refusals)
            return
        }
        self = .sent(names: plan.offers.map(\.name), phoneName: phoneName, refusals: plan.refusals)
    }

    public var sendsOffers: Bool {
        if case .sent = self { true } else { false }
    }
}
