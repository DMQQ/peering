import PeeringKit
import SwiftUI
import UIKit

/// The screen shown while a connection is being made. A slow attempt says so and offers a way out, a failure says what went wrong and stays until it is retried or dismissed, and success shows a checkmark before the reveal.
struct ConnectingView: View {
    let hostName: String?
    var failure: String?
    var isSlow: Bool
    /// True only after an already-paired Mac reaches `.ready`; first-time pairing moves on to its code, so it never claims success before confirmation.
    var isConnected: Bool
    var onDismiss: () -> Void
    var onCancel: () -> Void

    /// 0 reaching the Mac, 1 securing, 3 connected.
    var stage = 0
    var lastPicture: WallpaperStore.Prepared?

    @Environment(\.stageArrival) private var arrival
    /// Optional so a preview without a model still draws: it then offers no Retry.
    @Environment(SessionModel.self) private var model: SessionModel?

    var body: some View {
        ZStack {
            ColorPalette.backdrop.ignoresSafeArea().opacity(arrival.isInCard ? 0 : 1)
            ConnectingSequence(reached: isConnected ? 3 : stage, hostName: hostName, wallpaper: lastPicture, notice: notice, disconnect: onCancel, finished: {}, logName: "connect")
        }
    }

    private var notice: ConnectingNotice? {
        if let failure {
            return ConnectingNotice(text: failure, failure: ConnectingNotice.Failure(retry: retry, dismiss: onDismiss))
        }
        if isSlow {
            return ConnectingNotice(text: String(localized: "Still trying. The Mac has not answered yet."))
        }
        return nil
    }

    /// Nil where dialling again cannot help or there is no Mac on record to dial. See ``RetryOffer``.
    private var retry: (() -> Void)? {
        guard let model, model.offersRetryAfterFailure else { return nil }
        return {
            // The cover a relaunch opens on is not the screen a dial brings up, so it leaves first.
            let isRelaunchCover = model.connectingCover.isRelaunchCover
            if isRelaunchCover { onDismiss() }
            model.reconnectToLastHost()
            // Nothing was dialled: the Mac can only be waited for, which its card on the list says, or a paywall is in the way.
            if !isRelaunchCover, !model.isDialling { onDismiss() }
        }
    }
}

#if DEBUG
#Preview("Reaching the Mac") {
    ConnectingView(hostName: PreviewMacs.studio.name, isSlow: false, isConnected: false, onDismiss: {}, onCancel: {})
}

#Preview("Slow, offers a way out") {
    ConnectingView(hostName: PreviewMacs.studio.name, isSlow: true, isConnected: false, onDismiss: {}, onCancel: {})
}

#Preview("Failed, stays until read") {
    ConnectingView(
        hostName: PreviewMacs.studio.name,
        failure: "The Mac did not answer in time. Check that it is awake and that Peering is open on it, then try again.",
        isSlow: false,
        isConnected: false,
        onDismiss: {},
        onCancel: {}
    )
}

#Preview("Connected") {
    ConnectingView(hostName: PreviewMacs.studio.name, isSlow: false, isConnected: true, onDismiss: {}, onCancel: {})
}
#endif
