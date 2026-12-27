import Foundation
import PeeringKit
import RemoteCore

/// Asks for an App Store rating on the teardown of a session, after a couple of real sessions. The rule is ``PeeringKit/ReviewPromptPolicy``; the system decides whether the prompt actually appears.
extension SessionModel {
    private var reviewTally: ReviewPromptPolicy.Tally {
        get { .load() }
        set { newValue.save() }
    }

    func askForReviewIfDue(after record: ClientSessionRecord) {
        var tally = reviewTally
        tally.record(sessionDuration: record.duration)
        reviewTally = tally
        guard isReviewDue(tally) else { return }

        pendingReviewPrompt = Task { [weak self] in
            defer { self?.pendingReviewPrompt = nil }
            try? await Task.sleep(for: .seconds(ReviewPromptPolicy.askAfterSessionDelay))
            guard let self, !Task.isCancelled, !phase.holdsSession else { return }
            var tally = reviewTally
            // Asked again here: the subscription offer decided at the same teardown has had time to open its paywall by now.
            guard isReviewDue(tally) else { return }
            tally.lastAskedAt = Date()
            reviewTally = tally
            wantsReviewPrompt = true
        }
    }

    private func isReviewDue(_ tally: ReviewPromptPolicy.Tally) -> Bool {
        ReviewPromptPolicy.isDue(
            tally,
            hasPaywallOpen: paywallReason != nil,
            hasPendingOffer: pendingOffer != nil,
            now: Date()
        )
    }
}
