import PeeringKit
import RemoteCore
import SwiftUI

extension TerminalHubScreen {
    /// A visited page stays built. The pages sit side by side and slide with the strip, so a drag on it shows the next screen coming in.
    var pager: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                page(.agents) {
                    guide(.agents)
                    AgentToReviewCard()
                    if agentsSettled {
                        chatsSection
                        activeOnMacSection
                        agentsNotice
                        historySection
                    } else {
                        AgentsPagePlaceholder()
                    }
                    AgentRoutinesEntry()
                        .padding(.top, 20)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            page(.terminals) {
                guide(.terminals)
                terminalsSection
                terminalHistorySection
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            Group {
                if isBuilt(.files) { filesPage } else { Color.clear }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            }
            .frame(width: geometry.size.width * 3, height: geometry.size.height, alignment: .leading)
            .offset(x: -geometry.size.width * pagePosition)
        }
        // Pulled up under the bar, so a page scrolls beneath the notch and the blur there has something to blur. The hub sits below the bar with no safe area of its own, so the room to take back is where its frame starts.
        .padding(.top, -barInset)
        .mask { Rectangle().padding(.top, -barInset) }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { barInset = max(0, $0) }
    }
}
