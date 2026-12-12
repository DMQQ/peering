import PeeringKit
import SwiftUI

/// Over a picture that may be frozen on its last frame, from the first stall until the Mac answers again, through a move onto the relay or a redial. Takes every touch so nothing is typed or clicked into a picture the Mac no longer shows.
struct ReconnectingCard: View {
    let stage: LinkRecoveryIndicator.Stage
    let hostName: String?
    /// The last attempt's reason, shown between attempts in place of the stage's own wording.
    let failure: String?
    /// Redials made so far in this episode; 0 while the link is only stalled or moving.
    let attempt: Int
    let nextAttemptAt: Date?
    let retry: () -> Void
    let disconnect: () -> Void

    /// Below this the next redial is as good as a Retry, so none is offered.
    private static let retryWorthOffering: TimeInterval = 2

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let wait = nextAttemptAt.map { $0.timeIntervalSince(context.date) } ?? 0
            let offersRetry = wait >= Self.retryWorthOffering
            SessionNoticeCard(
                mark: .progress,
                title: title,
                detail: offersRetry ? String(localized: "Trying again in \(Int(wait.rounded(.up))) s.") : (failure ?? detail),
                steps: steps,
                retry: offersRetry ? retry : nil,
                disconnect: disconnect
            )
            .animation(Motion.tap, value: offersRetry)
        }
    }

    private var title: String {
        guard let hostName else { return String(localized: "Reconnecting") }
        return String(localized: "Reconnecting to \(hostName)")
    }

    private var detail: String {
        switch stage {
        case .movingToRelay:
            String(localized: "This network stopped reaching the Mac. Moving the session to Relay.")
        case .waitingForMac:
            String(localized: "Waiting for the Mac to answer. What you see may be out of date, so input is held.")
        case .redialling(_, let overRelay):
            switch overRelay {
            case true?: String(localized: "Connecting again over Relay.")
            case false?: String(localized: "Connecting again on this network.")
            case nil: String(localized: "Connecting again.")
            }
        }
    }

    /// Only once a redial has been made: a stall or a move onto the relay is not an attempt, and a track parked on 1 through one read as stuck.
    private var steps: SessionNoticeCard.Steps? {
        guard attempt > 0 else { return nil }
        let total = SessionModel.resumeReconnectDelays.count
        return .init(current: min(attempt, total), total: total)
    }
}
