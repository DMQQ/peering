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
    /// The path the session had when it dropped, as its chip reads.
    let previousPath: String?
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
                disconnect: disconnect,
                route: route
            )
            .animation(Motion.tap, value: offersRetry)
        }
    }

    /// Only when the reconnect changes network: the same path on both sides says nothing.
    private var route: (from: String, to: String)? {
        let target: String?
        switch stage {
        case .movingToRelay: target = ConnectionPath.relay.rawValue
        case .redialling(_, let overRelay): target = overRelay.map { $0 ? ConnectionPath.relay.rawValue : ConnectionPath.lan.rawValue }
        case .waitingForMac: target = nil
        }
        guard let previousPath, let target, previousPath != target else { return nil }
        return (previousPath, target)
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

#if DEBUG
/// The card with nothing wired to its buttons, in `stage`.
private func previewCard(
    _ stage: LinkRecoveryIndicator.Stage, hostName: String? = PreviewMacs.studio.name, failure: String? = nil,
    attempt: Int = 1, nextAttemptAt: Date? = nil, previousPath: String? = nil
) -> some View {
    ReconnectingCard(
        stage: stage, hostName: hostName, failure: failure, attempt: attempt,
        nextAttemptAt: nextAttemptAt, previousPath: previousPath, retry: {}, disconnect: {}
    )
    .padding()
    .background(ColorPalette.backdrop)
}

#Preview("Moving to relay") {
    previewCard(.movingToRelay, previousPath: "LAN")
}

#Preview("Waiting for the Mac") {
    previewCard(.waitingForMac)
}

#Preview("Redialling, first attempt") {
    previewCard(.redialling(attempt: 1, overRelay: false))
}

#Preview("Redialling over relay, third attempt, retry offered") {
    previewCard(.redialling(attempt: 3, overRelay: true), attempt: 3, nextAttemptAt: .now.addingTimeInterval(8))
}

#Preview("Redialling after a failure") {
    previewCard(
        .redialling(attempt: 2, overRelay: nil), failure: "The Mac did not answer in time.",
        attempt: 2, nextAttemptAt: .now.addingTimeInterval(4)
    )
}

#Preview("Redialling, no Mac name") {
    previewCard(.redialling(attempt: 2, overRelay: nil), hostName: nil, attempt: 2)
}
#endif
