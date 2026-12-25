import SwiftUI

/// The one card all three Live Activities are drawn from; they differ only in what they put in it.
struct ActivityCard: View {
    let symbol: String
    let tone: ActivityTone
    let name: String
    /// The state with any count folded in ("Connected · 3 shells"), one string so a narrow phone truncates the count, not the state.
    let status: String
    /// Nil until there is something to time; the system advances the clock from it.
    var startedAt: Date?
    var action: ActivityCardAction?

    var work: [SessionActivityAttributes.ContentState.Work] = []
    var plan: ActivityCardPlan?
    /// What the card is asking the person to approve.
    var ask: String?
    var hostID: String?
    var brand: AgentBrand?

    /// The Lock Screen cuts a card off at 160 points, which leaves room for two rows.
    static let workRows = 2
    /// A card pushed by the Mac names nothing it is doing.
    static let fallbackName = String(localized: "Coding agent")

    private var hasDetail: Bool { ask != nil || !work.isEmpty || plan != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if hasDetail { detail }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(ActivityPaint.ink)
        .background(ActivityBackdrop(hostID: hostID))
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    mark.accessibilityHidden(true)
                    Text(name)
                        .font(.system(.title3, design: .serif).weight(.bold))
                        .lineLimit(1)
                }
                ActivityStatusLine(tone: tone, status: status, startedAt: startedAt)
            }
            if let action {
                ActivityActionLink(action: action, tone: tone)
            }
        }
    }

    /// A small mark beside the name and no tile under it. Claude's artwork is a whole icon, so it keeps its own corners.
    @ViewBuilder private var mark: some View {
        let symbol = brand?.symbol ?? symbol
        if let artwork = AgentArtwork.asset(for: symbol) {
            Image(artwork)
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
                .clipShape(RoundedRectangle(cornerRadius: ActivityBadge.corner(18), style: .continuous))
        } else {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
        }
    }

    /// One block only: a question outranks the work, which outranks the plan.
    @ViewBuilder private var detail: some View {
        if let ask {
            ActivityAsk(text: ask, fill: ActivityPaint.wash)
        } else if !work.isEmpty {
            ActivityWorkList(work: work, limit: Self.workRows)
        } else if let plan {
            PlanBar(plan: plan, hue: tone.tint)
        }
    }
}
