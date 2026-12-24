import SwiftUI

/// The one card all three Live Activities are drawn from; they differ only in what they put in it.
struct ActivityCard: View {
    let symbol: String
    /// False where the subject is the Mac itself, which needs no mark over its own wallpaper.
    var marksSubject = true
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
    /// Small readings shown when there is no plan and no work, so the card is not half empty.
    var facts: [ActivityFact] = []
    var hostID: String?
    var brand: AgentBrand?

    /// The Lock Screen cuts a card off at 160 points, which leaves room for two rows.
    static let workRows = 2
    /// A card pushed by the Mac names nothing it is doing.
    static let fallbackName = String(localized: "Coding agent")

    /// Seven glyphs for `1:23:45`; a fixed box, not a maximum, because it decides where the text ends.
    static let timerWidth: CGFloat = 84

    /// The agent's colour stays on its own mark; everything else on the card follows the state.
    private var markFill: Color { brand?.color ?? tone.fill }

    var body: some View {
        HStack(spacing: 0) {
            ActivityBackdrop(hostID: hostID, symbol: brand?.symbol ?? (marksSubject ? symbol : nil), hue: markFill)
            VStack(alignment: .leading, spacing: 10) {
                header
                if hasDetail {
                    HStack(alignment: .bottom, spacing: 10) {
                        detail.frame(maxWidth: .infinity, alignment: .leading)
                        button
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(ActivityPaint.ink)
        .background(ActivityPaint.paper)
    }

    private var hasDetail: Bool { ask != nil || !work.isEmpty || plan != nil || !facts.isEmpty }

    @ViewBuilder private var button: some View {
        if let action {
            ActivityActionLink(action: action, tone: tone)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(name)
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    // A second line only where nothing else needs the height.
                    .lineLimit(hasDetail ? 1 : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let startedAt {
                    Text(startedAt, style: .timer)
                        .font(.system(.title2, design: .rounded).weight(.bold).monospacedDigit())
                        .lineLimit(1)
                        // A `.timer` ignores its frame's alignment and fills the width offered, so line alignment positions it and the frame stops it taking the row.
                        .multilineTextAlignment(.trailing)
                        .frame(width: Self.timerWidth, alignment: .trailing)
                }
            }
            HStack(spacing: 10) {
                Text(status)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(ActivityPaint.quietInk)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !hasDetail { button }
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
        } else if !facts.isEmpty {
            HStack(spacing: 6) {
                ForEach(facts.prefix(3)) { fact in
                    FactChip(fact: fact, fill: ActivityPaint.quietFill)
                }
            }
        }
    }
}
