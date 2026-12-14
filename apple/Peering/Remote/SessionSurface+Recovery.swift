import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    var linkRecoverySignals: LinkRecoveryIndicator.Signals {
        let session = model.activeSession
        return LinkRecoveryIndicator.Signals(
            isReady: model.phase == .ready,
            isStalled: model.linkIsStalled,
            isBeingPutBack: model.isBeingPutBack,
            canMoveToRelay: session?.connectionPath == .lan && session?.wire?.relayAccess != nil,
            attempt: model.reconnectAttempt,
            overRelay: session?.connectionPath.map { $0 != .lan },
            lastAnswerAt: session?.lastControlAnswerAt
        )
    }

    func updateLinkRecovery() {
        linkRecoveryRecheckAt = linkRecovery.update(linkRecoverySignals, now: .now)
    }

    /// The indicator comes down only on a later look, once the link has stayed healthy; nothing else changes to prompt that look.
    func recheckLinkRecoveryWhenDue() async {
        guard let due = linkRecoveryRecheckAt else { return }
        try? await Task.sleep(until: due, clock: .continuous)
        guard !Task.isCancelled else { return }
        updateLinkRecovery()
    }

    /// Before the first picture the placeholder already says the session is on its way.
    var showsReconnectingCard: Bool {
        linkRecovery.stage != nil && !showsConnectingSequence && (model.frameArrived > 0 || model.isBeingPutBack)
    }

    @ViewBuilder
    var reconnectingCard: some View {
        if showsReconnectingCard, let stage = linkRecovery.stage {
            ReconnectingCard(
                stage: stage,
                hostName: model.shownHostName,
                failure: failureBetweenAttempts,
                attempt: model.activeSession?.reconnectAttempt ?? 0,
                nextAttemptAt: model.activeSession?.nextReconnectAt,
                previousPath: model.sessionPath?.chipTitle,
                retry: { model.activeSession?.retryNow() },
                disconnect: endShownSession,
                wallpaper: model.currentHostID.flatMap(WallpaperStore.cached(hostID:))
            )
            .transition(.opacity)
        }
    }

    private var failureBetweenAttempts: String? {
        guard case .failed(let message) = model.phase else { return nil }
        return message
    }

    func endShownSession() {
        guard let id = model.activeSession?.id else { return }
        model.endSession(id)
    }
}
