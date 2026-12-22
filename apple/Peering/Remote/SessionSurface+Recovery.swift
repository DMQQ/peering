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
            lastAnswerAt: session?.lastControlAnswerAt,
            framesDelivered: model.frameArrived,
            isCoveredBySequence: showsConnectingSequence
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
        ReconnectingOverlay(
            stage: showsReconnectingCard ? linkRecovery.stage : nil,
            linkRecovered: model.phase == .ready && !model.isBeingPutBack
        ) { stage, isRecovered in
            ReconnectingCard(
                stage: stage,
                hostName: model.shownHostName,
                failure: failureBetweenAttempts,
                attempt: model.activeSession?.reconnectAttempt ?? 0,
                nextAttemptAt: model.activeSession?.nextReconnectAt,
                reached: reachedStep(for: stage, isRecovered: isRecovered),
                retry: { model.activeSession?.retryNow() },
                disconnect: endShownSession,
                wallpaper: model.currentHostID.flatMap(WallpaperStore.cached(hostID:))
            )
            .task(id: model.currentHostID) {
                if let hostID = model.currentHostID { await WallpaperStore.prepareAhead(hostID: hostID) }
            }
        }
    }

    /// A redial passes through a handshake and a first picture the stage does not name; a stall has only the Mac's answer to wait for.
    private func reachedStep(for stage: LinkRecoveryIndicator.Stage, isRecovered: Bool) -> ReconnectChecklist.Reached {
        if isRecovered { return .recovered }
        guard case .redialling = stage else { return .nothingYet }
        switch model.phase {
        case .handshaking: return .handshake
        case .ready: return .ready
        default: return .nothingYet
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
