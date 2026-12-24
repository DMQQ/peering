import SwiftUI

/// The expanded Dynamic Island: the card's parts on the system's black. All of it sits below the
/// sensor, because a title in the top row is cut to a few letters.
struct ActivityIslandContent<Detail: View>: View {
    let symbol: String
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
                ActivityBadge(symbol: symbol, hue: badge ?? ActivityPaint.quietFill)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                        .font(.system(.title3, design: .serif).weight(.bold))
                        .lineLimit(1)
                    ActivityStatusLine(tone: tone, status: status, startedAt: startedAt, figure: figure)
                }
                if let action {
                    ActivityActionLink(action: action, tone: tone)
                }
            }
            detail.frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
    }
}
