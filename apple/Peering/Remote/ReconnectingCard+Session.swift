import PeeringKit
import SwiftUI

extension ReconnectingCard {
    /// The card told from the session on screen, for the two places that show it: over the session's picture, and over the whole app while a relaunch puts the last Mac back.
    init(
        model: SessionModel, stage: LinkRecoveryIndicator.Stage, origin: ReconnectChecklist.Origin,
        reached: ReconnectChecklist.Reached, hostName: String?, disconnect: @escaping () -> Void,
        wallpaper: WallpaperStore.Prepared?
    ) {
        self.init(
            stage: stage,
            hostName: hostName,
            failure: model.failureMessage,
            attempt: model.activeSession?.reconnectAttempt ?? 0,
            nextAttemptAt: model.activeSession?.nextReconnectAt,
            reached: reached,
            origin: origin,
            retry: { model.activeSession?.retryNow() },
            disconnect: disconnect,
            wallpaper: wallpaper
        )
    }
}
