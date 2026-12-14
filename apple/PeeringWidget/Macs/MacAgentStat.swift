import SwiftUI
import WidgetKit

/// What this Mac's agent chats are doing, only when there is something to say: waiting on the person first, else busy.
struct MacAgentStat: View {
    let row: MacsEntry.Row

    var body: some View {
        if row.waitingChats > 0 {
            Text("\(row.waitingChats) waiting on you")
                .foregroundStyle(WidgetStyle.stateOnDark)
                .font(WidgetStyle.detail)
                .lineLimit(1)
        } else if row.workingChats > 0 {
            Text("\(row.workingChats) working")
                .foregroundStyle(.white.opacity(0.6))
                .font(WidgetStyle.detail)
                .lineLimit(1)
        }
    }
}
