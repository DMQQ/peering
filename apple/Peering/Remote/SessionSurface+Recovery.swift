import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    var linkRecoverySignals: LinkRecoveryIndicator.Signals { connectingTrigger.link }

    func updateLinkRecovery() {
        updateSessionCover()
    }

    /// The indicator comes down only on a later look, once the link has stayed healthy; nothing else changes to prompt that look.
    func recheckLinkRecoveryWhenDue() async {
        guard let due = linkRecoveryRecheckAt else { return }
        try? await Task.sleep(until: due, clock: .continuous)
        guard !Task.isCancelled else { return }
        updateLinkRecovery()
    }

    /// True from the moment a reconnect owns the screen, which is before its card has waited out the grace.
    var showsReconnectingCard: Bool { sessionCover.screen == .reconnecting }

    @ViewBuilder
    var reconnectingCard: some View {
        ReconnectingOverlay(
            reconnect: sessionCover.reconnect,
            linkRecovered: model.phase == .ready && !model.isBeingPutBack,
            shownChanged: { model.connectingCover.showsReconnectingCard = $0 }
        ) { reconnect, isRecovered in
            ReconnectingCard(
                model: model, stage: reconnect.stage, origin: reconnect.origin,
                reached: reachedStep(for: reconnect.stage, isRecovered: isRecovered),
                hostName: model.shownHostName, disconnect: endShownSession, wallpaper: coverWallpaper
            )
        }
    }

    /// A redial passes through a handshake and a first picture the stage does not name; a stall has only the Mac's answer to wait for.
    private func reachedStep(for stage: LinkRecoveryIndicator.Stage, isRecovered: Bool) -> ReconnectChecklist.Reached {
        if isRecovered { return .recovered }
        guard case .redialling = stage else { return .nothingYet }
        return ReconnectChecklist.Reached(redialPhase: model.phase)
    }

    func endShownSession() {
        guard let id = model.activeSession?.id else { return }
        model.endSession(id)
    }
}
