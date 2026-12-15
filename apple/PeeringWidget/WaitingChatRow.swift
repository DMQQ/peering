import SwiftUI
import WidgetKit

/// One chat that is asking for an answer: its icon, its name, where it runs and what it asks, and a blue Answer button that opens the question.
struct WaitingChatRow: View {
    let chat: AgentChatSnapshot
    /// Only set when the phone knows more than one Mac, so a single-Mac owner is not told the obvious.
    let macName: String?
    var showsActivity = true

    var body: some View {
        Link(destination: chat.url) {
            HStack(spacing: 10) {
                WidgetIconTile(systemImage: chat.symbol, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(chat.title)
                        .font(WidgetStyle.rowTitle)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    (Text(verbatim: location.isEmpty ? "" : location + " · ") + Text(chat.updatedAt, style: .relative))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                    if showsActivity, let activity = chat.activity, !activity.isEmpty {
                        Text(activity)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                    }
                }
                .privacySensitive()
                Spacer(minLength: 0)
                WidgetActionLabel(title: String(localized: "Answer"), systemImage: "arrow.up.right")
            }
        }
    }

    private var location: String {
        [macName, chat.folder.isEmpty ? nil : (chat.folder as NSString).lastPathComponent]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

/// The Mac a chat runs on, by name, when there is a choice of Macs.
func waitingChatMacName(_ chat: AgentChatSnapshot) -> String? {
    let macs = SharedStore.knownMacs
    guard macs.count > 1, let id = chat.hostID else { return nil }
    return macs.first { $0.id == id }?.name
}
