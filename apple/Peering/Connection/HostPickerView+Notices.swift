import SwiftUI

extension HomeTab {
    private enum Notice: Hashable {
        case connectionFailed, noIdentity, pairingsUnreadable
    }

    private var notices: [Notice] {
        var notices: [Notice] = []
        if showsUnacknowledgedFailure { notices.append(.connectionFailed) }
        if model.identityFailure != nil { notices.append(.noIdentity) }
        if model.pinsUnreadableNoticeShown { notices.append(.pairingsUnreadable) }
        return notices
    }

    /// What has gone wrong: one card as it is, several side by side so they do not push the Macs off the screen.
    @ViewBuilder var noticeCards: some View {
        let notices = notices
        if notices.count == 1 {
            card(notices[0])
        } else if notices.count > 1 {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(notices, id: \.self) { notice in
                        // Short of the full width, so the next one shows at the edge.
                        card(notice).containerRelativeFrame(.horizontal) { width, _ in width - 32 }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }

    @ViewBuilder private func card(_ notice: Notice) -> some View {
        switch notice {
        case .connectionFailed: connectionFailureCard
        case .noIdentity: if let failure = model.identityFailure { identityFailureCard(failure) }
        case .pairingsUnreadable: pinsUnreadableCard
        }
    }
}
