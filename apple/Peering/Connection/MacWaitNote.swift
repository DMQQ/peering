import PeeringKit
import SwiftUI

/// Under the card of a paired Mac that was tapped while nothing could reach it: what the wait is for and the way to stop it, then what to check once it has run out.
struct MacWaitNote: View {
    let status: MacWait.Status
    /// The reason a paired Mac is only looked for nearby, so the note can say how to reach it from elsewhere.
    let relayIsOff: Bool
    let platform: HostPlatform
    let stop: () -> Void
    let lookAgain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: status == .looking ? .center : .top, spacing: 12) {
                Text(platform.adapt(message))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if status == .looking {
                    Button(action: stop) { Text("Cancel").noticeAction() }
                        .buttonStyle(RailButtonStyle(scale: 0.97))
                        .accessibilityLabel("Stop looking for this Mac")
                } else {
                    dismissButton
                }
            }
            if status == .notFound {
                Button(action: lookAgain) {
                    Text("Look again").frame(maxWidth: .infinity).noticeAction(isPrimary: true)
                }
                .buttonStyle(RailButtonStyle(scale: 0.97))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private var message: String {
        switch status {
        case .looking:
            String(localized: "It connects as soon as it shows up on this network.")
        case .notFound where relayIsOff:
            String(localized: "This Mac did not show up on this network. Check that it is awake, that Peering is open on it, and that both devices are on the same Wi-Fi. To reach it from another network, turn on Allow relay connections in Settings.")
        case .notFound:
            String(localized: "This Mac did not show up on this network. Check that it is awake, that Peering is open on it, and that both devices are on the same Wi-Fi.")
        }
    }

    private var dismissButton: some View {
        Button(action: stop) {
            Image(systemName: "xmark")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .fingerTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dismiss")
    }
}

#if DEBUG
#Preview("Looking for the Mac") {
    MacWaitNote(status: .looking, relayIsOff: true, platform: .mac, stop: {}, lookAgain: {})
        .padding()
        .background(ColorPalette.backdrop)
}

#Preview("Not found, relay off") {
    MacWaitNote(status: .notFound, relayIsOff: true, platform: .mac, stop: {}, lookAgain: {})
        .padding()
        .background(ColorPalette.backdrop)
}
#endif
