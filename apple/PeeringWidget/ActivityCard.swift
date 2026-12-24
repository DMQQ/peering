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
    /// Offered beside ``action`` where the card has nothing else to show.
    var opening: ActivityCardAction?

    var work: [SessionActivityAttributes.ContentState.Work] = []
    var plan: ActivityCardPlan?
    /// What the card is asking the person to approve.
    var ask: String?
    var hostID: String?
    var brand: AgentBrand?

    /// The Lock Screen cuts a card off at 160 points, which leaves room for two rows.
    static let workRows = 2
    /// Under the 160 the system cuts at, so a card with one row is not a thin strip.
    static let minHeight: CGFloat = 132
    /// A card pushed by the Mac names nothing it is doing.
    static let fallbackName = String(localized: "Coding agent")

    /// The agent's colour stays on its own mark; everything else is quiet.
    private var markFill: Color { brand?.color ?? ActivityPaint.quietFill }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if hasDetail { detail } else { buttons }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: Self.minHeight, alignment: .leading)
        .foregroundStyle(ActivityPaint.ink)
        .background(ActivityBackdrop(hostID: hostID))
    }

    private var header: some View {
        HStack(spacing: 11) {
            ActivityBadge(symbol: brand?.symbol ?? symbol, hue: markFill, size: 46)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(.title2, design: .serif).weight(.bold))
                    .lineLimit(1)
                ActivityStatusLine(tone: tone, status: status, startedAt: startedAt)
            }
            // With nothing under the header the button moves down there, large.
            if let action, hasDetail {
                ActivityActionLink(action: action, tone: tone)
            }
        }
    }

    private var hasDetail: Bool { ask != nil || !work.isEmpty || plan != nil }

    private var buttons: some View {
        HStack(spacing: 10) {
            if let opening {
                ActivityActionLink(action: opening, tone: tone, isWide: true)
            }
            if let action {
                ActivityActionLink(action: action, tone: tone, isWide: true)
            }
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
