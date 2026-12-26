import SwiftUI

/// One thing a card can do, which is always a link: a widget cannot run the app's code, so every
/// control on one of these is a URL the app answers.
struct ActivityCardAction {
    let title: String
    let url: URL
    /// Drawn beside the title on the Mac session's button.
    var systemImage: String?
    /// The thing the card exists to get done, drawn in the state's colour instead of the quiet fill.
    var isProminent = false
    var isEnding = false
}

struct ActivityActionLink: View {
    let action: ActivityCardAction
    let tone: ActivityTone

    var body: some View {
        Link(destination: action.url) {
            Text(action.title)
                .font(.system(size: 15, weight: .bold, design: .default))
                .foregroundStyle(foreground)
                .lineLimit(1)
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                // A fill and a rim, not the system's glass: over the wallpaper it drew nothing at all, label included.
                .background(fill, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 0.5))
                .fixedSize()
        }
    }

    private var fill: Color {
        if action.isProminent { return tone.fill }
        return action.isEnding ? ActivityPaint.endFill : ActivityPaint.quietFill
    }

    private var foreground: Color {
        if action.isProminent { return ActivityPaint.ink }
        return action.isEnding ? ActivityPaint.endInk : ActivityPaint.ink
    }
}

/// The Mac session's one control, small, with how long the session has run inside it.
struct ActivityTimerButton: View {
    let action: ActivityCardAction
    let tone: ActivityTone
    var startedAt: Date?

    var body: some View {
        Link(destination: action.url) {
            HStack(spacing: 6) {
                if let systemImage = action.systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .bold))
                        .accessibilityHidden(true)
                }
                Text(action.title)
                if let startedAt { clock(since: startedAt) }
            }
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .lineLimit(1)
            .foregroundStyle(ActivityPaint.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(action.isEnding ? ActivityPaint.endInk : tone.fill, in: Capsule())
            .fixedSize()
        }
    }

    /// A `.timer` fills whatever width it is offered, so it is laid over the widest figure of its length: the capsule then ends where the digits do.
    private func clock(since start: Date) -> some View {
        Text(verbatim: Date().timeIntervalSince(start) < 3600 ? "00:00" : "0:00:00")
            .hidden()
            .overlay {
                Text(start, style: .timer)
                    .multilineTextAlignment(.center)
                    // The hour turns over without a redraw, and the longer figure must still fit.
                    .minimumScaleFactor(0.7)
            }
    }
}

/// The command or edit an agent is waiting to run, in the monospaced face of the chat.
struct ActivityAsk: View {
    let text: String
    let fill: Color

    var body: some View {
        Text(text)
            .font(.system(.footnote, design: .monospaced).weight(.semibold))
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(fill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

struct ActivityWorkList: View {
    let work: [SessionActivityAttributes.ContentState.Work]
    let limit: Int
    /// Off where the column is too narrow for it: it drew as a lone ellipsis.
    var showsDetail = true

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(work.prefix(limit)), id: \.self) { item in
                HStack(spacing: 6) {
                    Circle()
                        .fill(tone(for: item.state).tint)
                        .frame(width: 7, height: 7)
                    Text(item.name.isEmpty ? ActivityCard.fallbackName : item.name)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .layoutPriority(1)
                    // The word only where it is the point: waiting on the user.
                    if item.state != .live {
                        Text(item.state == .waiting ? "Waiting" : "Failed")
                            .font(.caption2.weight(.bold))
                    } else if showsDetail, let detail = item.detail {
                        Text(detail)
                            .font(.caption2)
                            .opacity(0.65)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if item == work.prefix(limit).last, work.count > limit {
                        Text("+\(work.count - limit) more")
                            .font(.caption2)
                            .opacity(0.65)
                            .fixedSize()
                    }
                }
            }
        }
    }

    private func tone(for state: SessionActivityAttributes.ContentState.Work.State) -> ActivityTone {
        switch state {
        case .live: .live
        case .waiting: .pending
        case .failed: .lost
        }
    }
}
