import SwiftUI

/// The expanded Dynamic Island: the card's parts on the system's black. All of it sits below the
/// sensor, because a title in the top row is cut to a few letters.
struct ActivityIslandContent<Detail: View>: View {
    let symbol: String
    let hue: Color
    /// The agent's own mark colour, where there is an agent.
    var badge: Color?
    let tone: ActivityTone
    let name: String
    let status: String
    var startedAt: Date?
    /// A short count such as `3/5`, where there is no clock.
    var figure: String?
    var action: ActivityCardAction?
    @ViewBuilder var detail: Detail

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                ActivityBadge(symbol: symbol, hue: badge ?? tone.fill)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .lineLimit(1)
                    Text(status)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            HStack(alignment: .bottom, spacing: 10) {
                detail.frame(maxWidth: .infinity, alignment: .leading)
                if let action {
                    ActivityActionLink(action: action, tone: tone)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var trailing: some View {
        if let startedAt {
            Text(startedAt, style: .timer)
                .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                .foregroundStyle(hue)
                .multilineTextAlignment(.trailing)
                .frame(width: ActivityCard.timerWidth, alignment: .trailing)
        } else if let figure {
            Text(figure)
                .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                .foregroundStyle(hue)
        }
    }
}
