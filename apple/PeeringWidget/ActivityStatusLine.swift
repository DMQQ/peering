import SwiftUI

/// The state under a card's name: a dot in its colour, the words, and how long it has been as a thin figure.
struct ActivityStatusLine: View {
    let tone: ActivityTone
    let status: String
    var startedAt: Date?
    /// A short count such as `3/5`, where there is no clock.
    var figure: String?

    var body: some View {
        HStack(spacing: 5) {
            if tone == .pending {
                Circle()
                    .fill(tone.tint)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
            }
            Text(status)
                .lineLimit(1)
            if let startedAt {
                Text(verbatim: "·")
                Text(startedAt, style: .timer)
                    .fontWeight(.light)
                    .monospacedDigit()
                    .lineLimit(1)
                    // A `.timer` fills whatever width it is offered, so it gets a fixed one.
                    .frame(width: 62, alignment: .leading)
            } else if let figure {
                Text(verbatim: "· " + figure)
                    .fontWeight(.light)
                    .monospacedDigit()
            }
        }
        .font(.subheadline)
        .foregroundStyle(ActivityPaint.quietInk)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
