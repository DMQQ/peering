import SwiftUI

/// One thing a card can do, which is always a link: a widget cannot run the app's code, so every
/// control on one of these is a URL the app answers.
struct ActivityCardAction {
    let title: String
    let url: URL
    /// The thing the card exists to get done, drawn in the state's colour instead of the quiet fill.
    var isProminent = false
    var isEnding = false
}

struct ActivityActionLink: View {
    let action: ActivityCardAction
    let tone: ActivityTone
    var isWide = false

    var body: some View {
        Link(destination: action.url) {
            Text(action.title)
                .font(.system(size: 15, weight: .bold, design: .default))
                .foregroundStyle(foreground)
                .lineLimit(1)
                .padding(.horizontal, 18)
                .padding(.vertical, isWide ? 12 : 8)
                .frame(maxWidth: isWide ? .infinity : nil)
                // A fill and a rim, not the system's glass: over the wallpaper it drew nothing at all, label included.
                .background(fill, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 0.5))
                .fixedSize(horizontal: !isWide, vertical: true)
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
                    } else if let detail = item.detail {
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
