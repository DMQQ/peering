import PeeringKit
import SwiftUI
import UIKit

/// The screen shown while a connection is being made. A slow attempt says so and offers a way out, a failure says what went wrong and stays until read, and success shows a checkmark before the reveal.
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

    var body: some View {
        ZStack {
            ColorPalette.backdrop.ignoresSafeArea()
            ConnectingSequence(reached: isConnected ? 3 : stage, hostName: hostName, wallpaper: lastPicture, notice: notice) {}
        }
        .overlay(alignment: .bottom) {
            if failure == nil, !isConnected { ConnectingDisconnectButton(action: onCancel) }
        }
    }

    private var notice: ConnectingNotice? {
        if let failure {
            return ConnectingNotice(text: failure, isFailure: true, actionTitle: String(localized: "Dismiss"), action: onDismiss)
        }
        if isSlow {
            return ConnectingNotice(
                text: String(localized: "Still trying. The Mac has not answered yet."),
                isFailure: false,
                actionTitle: "",
                action: {}
            )
        }
        return nil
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
        failure: "The relay did not answer.",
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
