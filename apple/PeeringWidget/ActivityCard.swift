import SwiftUI

/// The one card both Live Activities are drawn from; they differ only in what they put in it.
struct ActivityCard: View {
    let symbol: String
    let tone: ActivityTone
    let name: String
    /// The state with any count folded in ("Connected · 3 shells"), one string so a narrow phone truncates the count, not the state.
    let status: String
    /// Nil until there is something to time; the system advances the clock from it.
    var startedAt: Date?
    var action: ActivityCardAction?
    /// Set where the state is the point (an agent chat): tints the status line and the tile in the tone's colour.
    var statusSymbol: String?

    var work: [SessionActivityAttributes.ContentState.Work] = []
    var plan: ActivityCardPlan?
    /// What the card is asking the person to approve, shown as a quoted block under the header.
    var ask: String?
    /// Up to three small readings under the header, so a card with no plan and no work is not half empty.
    var facts: [ActivityFact] = []
    /// Whose wallpaper the card and its tile show.
    var hostID: String?
    var brand: AgentBrand?

    static let workRows = 3
    /// A card pushed by the Mac names nothing it is doing.
    static let fallbackName = String(localized: "Coding agent")

    static let tile: CGFloat = 46
    static let tileCorner = tile * 0.286
    static let tileGlyph = tile * 0.405

    /// Seven glyphs for `1:23:45`; a fixed box, not a maximum, because it decides where the text ends.
    static let timerWidth: CGFloat = 68

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            sessionRow
            if let ask {
                ActivityAsk(text: ask, tone: tone)
            }
            // Pending work takes the tiles' place: the Lock Screen caps the card's height, and both did not fit.
            if work.isEmpty, !facts.isEmpty {
                HStack(spacing: 8) {
                    ForEach(facts.prefix(3)) { fact in
                        FactTile(fact: fact)
                    }
                }
            }
            if let plan {
                PlanBar(plan: plan, tone: tone)
            }
            if !work.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(Array(work.prefix(Self.workRows)), id: \.self) { item in
                        workRow(item)
                    }
                    if work.count > Self.workRows {
                        Text("+\(work.count - Self.workRows) more")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
        }
        // The card claims the width: an activity is laid out at its ideal size and centred, and a `Spacer` only takes the room it is offered.
        .frame(maxWidth: .infinity, alignment: .leading)
        // The system rounds the card's corners by about 24pt, so the tile and the clock need more than 14 to stay clear of the curve.
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background { ActivityBackdrop(hostID: hostID) }
    }

    private func workRow(_ item: SessionActivityAttributes.ContentState.Work) -> some View {
        HStack(spacing: 8) {
            Image(systemName: item.symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 15, alignment: .leading)

            Text(item.name.isEmpty ? Self.fallbackName : item.name)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)

            if let detail = item.detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            // The word only where it is the point: waiting on the user.
            if item.state != .live {
                Text(item.state == .waiting ? "Waiting" : "Failed")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(tone(for: item.state))
            }

            Circle()
                .fill(tone(for: item.state))
                .frame(width: 7, height: 7)
        }
    }

    private func tone(for state: SessionActivityAttributes.ContentState.Work.State) -> Color {
        switch state {
        case .live: return ActivityTone.live.tint
        case .waiting: return ActivityTone.pending.tint
        case .failed: return ActivityTone.lost.tint
        }
    }

    private var sessionRow: some View {
        HStack(spacing: 14) {
            ActivityTile(symbol: symbol, tone: tone, isTinted: statusSymbol != nil, hostID: hostID, brand: brand)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(name)
                        .font(.headline)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    if let startedAt {
                        Text(startedAt, style: .timer)
                            .font(.body.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                            // A `.timer` ignores its frame's alignment and fills the width offered, so line alignment positions it and the frame stops it taking the row.
                            .multilineTextAlignment(.trailing)
                            .frame(width: ActivityCard.timerWidth, alignment: .trailing)
                    }
                }

                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        if let statusSymbol {
                            Image(systemName: statusSymbol)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(tone.tint)
                        }
                        Text(status)
                            .font(.subheadline)
                            .foregroundStyle(statusSymbol == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(tone.tint))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    if let action {
                        Link(destination: action.url) {
                            Text(action.title).activityAction(prominentIn: action.isProminent ? tone : nil)
                        }
                        .fixedSize()
                    }
                }
            }
        }
    }
}

/// One thing a card can do, which is always a link: a widget cannot run the app's code, so every
/// control on one of these is a URL the app answers.
struct ActivityCardAction {
    let title: String
    let url: URL
    /// The thing the card exists to get done, drawn in the state's colour instead of the quiet white capsule.
    var isProminent = false
}

/// The command or edit an agent is waiting to run, in the monospaced face of the chat, with a bar in the waiting colour.
private struct ActivityAsk: View {
    let text: String
    let tone: ActivityTone

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(tone.tint)
                .frame(width: 3)
            Text(text)
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(tone.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// The subject of the card, with the state in a dot on its corner: the agent's mark for a chat, the Mac's wallpaper for a session.
private struct ActivityTile: View {
    let symbol: String
    let tone: ActivityTone
    let isTinted: Bool
    let hostID: String?
    let brand: AgentBrand?

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: ActivityCard.tileCorner, style: .continuous) }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Image(systemName: brand?.symbol ?? symbol)
                .font(.system(size: ActivityCard.tileGlyph, weight: brand == nil ? .medium : .bold))
                .foregroundStyle(brand == nil && isTinted ? tone.tint : .white)
                .frame(width: ActivityCard.tile, height: ActivityCard.tile)
                .background { fill }
                .clipShape(shape)

            Circle()
                .fill(tone.tint)
                .frame(width: 11, height: 11)
                .overlay(Circle().strokeBorder(.black, lineWidth: 2))
                .offset(x: 3, y: 3)
        }
        // The kind is in the glyph, which VoiceOver reads as a symbol name, so the words carry the state.
        .accessibilityHidden(true)
    }

    @ViewBuilder private var fill: some View {
        if let brand {
            brand.color
        } else if let hostID, let wallpaper = WidgetWallpaper.image(hostID: hostID, maxPixels: 140) {
            Image(decorative: wallpaper, scale: 1)
                .resizable()
                .scaledToFill()
                .overlay(.black.opacity(0.25))
        } else {
            isTinted ? tone.tint.opacity(0.22) : Color.white.opacity(0.12)
        }
    }
}

private extension View {
    func activityAction(prominentIn tone: ActivityTone? = nil) -> some View {
        font(.system(size: 13, weight: .semibold))
            .foregroundStyle(tone == nil ? Color.white.opacity(0.9) : .black.opacity(0.85))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(tone?.tint ?? .white.opacity(0.18), in: Capsule())
    }
}
