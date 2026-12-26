import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SessionSurface {
    /// A Mac being put back is neither green nor red: the frames stopping is why the retry exists.
    /// Read from the session, not `isResuming`: that flag clears on the first phase holding a session, which a dial is.
    var isReconnectingToMac: Bool { model.isBeingPutBack }

    /// Only the poor band speaks: "Slow" at 40 ms and up would be on screen for most relayed sessions, and a word that is always there is not a warning.
    var slowConnectionLabel: String? {
        guard model.phase == .ready, model.isVideoStreaming, model.latencyIsPoor else { return nil }
        return LatencyQuality.poor.pillLabel
    }

    /// Amber is the palette's caution: a reconnection is not a failure.
    var connectionDotTint: Color {
        if isReconnectingToMac || slowConnectionLabel != nil { return ColorPalette.caution }
        if model.isVideoStreaming { return .green }
        // Red is for a picture that stopped; before the first one the session is still opening.
        return model.activeSession?.hasHadPicture == true ? .red : ColorPalette.caution
    }

    var connectionDotLabel: String {
        if isReconnectingToMac { return model.hostPlatform.adapt(String(localized: "Reconnecting to the Mac")) }
        if slowConnectionLabel != nil { return LatencyQuality.poor.spokenLabel }
        return model.isVideoStreaming ? String(localized: "Connected") : String(localized: "Not streaming")
    }

    var connectionPathChip: some View {
        Text(connectionPathTitle)
            .font(.caption2.weight(.bold))
            .tracking(0.5)
            .foregroundStyle(.secondary)
            .pillChip()
            .accessibilityLabel("Connection path, \(connectionPathTitle)")
    }

    private var connectionPathTitle: String {
        model.sessionPath?.chipTitle ?? "None"
    }
}
