import PeeringKit
import RemoteCore
import SwiftUI

extension TerminalHubScreen {
    /// A visited page stays built. The pages sit side by side and slide with the strip, so a drag on it shows the next screen coming in.
    var pager: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                page(.agents) {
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
            .modifier(HubPageSlide(paging: paging, tab: tab, pageWidth: geometry.size.width))
        }
        // Pulled up under the bar, so a page scrolls beneath the notch and the blur there has something to blur. The hub sits below the bar with no safe area of its own, so the room to take back is where its frame starts.
        .padding(.top, -barInset)
        .mask { Rectangle().padding(.top, -barInset) }
        .onGeometryChange(for: CGRect.self) { [screenWidth = DeviceScene.window?.screen.bounds.width] hub in
            // Dragged back, the page runs past the screen's right edge. Its bar stays where it rests, or every step of the drag rebuilds all three pages.
            var bar = hub.frame(in: .global).barAbove
            if let screenWidth { bar.origin.x = min(bar.minX, max(0, screenWidth - bar.width)) }
            return bar.settled
        } action: { barFrame = $0 }
        // The bar holds the back and help buttons, which a file the Mac sends must not lie over.
        .reportsTopChrome([barFrame], isOverPicture: false)
    }

    /// The bar's height, the room each page keeps at its top now that the pages run under it.
    var barInset: CGFloat { barFrame.height }
}
