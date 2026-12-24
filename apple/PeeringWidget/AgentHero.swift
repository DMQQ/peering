import SwiftUI
import WidgetKit

/// A medium widget with one chat to show: whose it is, its name large, what it is doing, and the way in.
struct AgentHero: View {
    let chat: AgentChatSnapshot
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                AgentStateTile(chat: chat, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(AgentBrand(chatSymbol: chat.symbol).name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text((chat.folder as NSString).lastPathComponent)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .privacySensitive()
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                WidgetActionLabel(title: chat.state == .needsYou ? String(localized: "Answer") : String(localized: "Open"), systemImage: "arrow.up.right")
            }
            Spacer(minLength: 8)
            Text(chat.title)
                .font(WidgetStyle.display(19)).tracking(WidgetStyle.tracking(for: 19))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .privacySensitive()
            VStack(alignment: .leading, spacing: 5) {
                Text(chat.line(isStale: isStale))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(chat.state == .finished ? .white.opacity(0.6) : AgentStateTile.tint(chat.state))
                    .lineLimit(1)
                    .privacySensitive()
                if chat.hasUnfinishedPlan, !isStale {
                    PlanSegments(done: chat.planDone, total: chat.planTotal, current: AgentStateTile.tint(chat.state))
                        .frame(maxWidth: 140)
                }
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
