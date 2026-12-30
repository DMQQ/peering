import SwiftUI
import WidgetKit

/// The Mac session on the Lock Screen, laid out as the medium Macs widget: the words and the way out, beside the Mac itself.
struct SessionActivityCard: View {
    let name: String
    let status: String
    let tone: ActivityTone
    var startedAt: Date?
    let action: ActivityCardAction
    /// Takes the status line's place, one item and a count of the rest: the 160 points the card is cut at hold no list.
    var work: [SessionActivityAttributes.ContentState.Work] = []
    /// In colour in every state: a card offering Restore is about a Mac that is still there.
    var wallpaper: CGImage?
    var frame: ComputerFrame?

    struct Background: View {
        let wallpaper: CGImage?

        var body: some View {
            WallpaperBackdrop(wallpaper: wallpaper, style: .ambient)
        }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(WidgetStyle.display(24)).tracking(WidgetStyle.tracking(for: 24))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if work.isEmpty {
                    ActivityStatusLine(tone: tone, status: status)
                } else {
                    ActivityWorkList(work: work, limit: 1, showsDetail: false)
                }
                ActivityTimerButton(action: action, tone: tone, startedAt: startedAt)
                    .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            MacFigure(frame: frame, wallpaper: wallpaper, width: 132)
        }
        .foregroundStyle(ActivityPaint.ink)
    }
}
