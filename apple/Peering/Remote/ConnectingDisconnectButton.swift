import SwiftUI

/// A way out for someone who changed their mind, in view from the first second of a connection and not only once the attempt turns slow.
struct ConnectingDisconnectButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DisconnectLabel()
        }
        .buttonStyle(RailButtonStyle(scale: 0.96))
        .padding(.horizontal, 40)
        .padding(.bottom, 24)
        .transition(.opacity)
    }
}

/// The one look of Disconnect, shared by the connecting and the reconnecting screens so the two do not drift apart.
struct DisconnectLabel: View {
    var systemImage: String?

    var body: some View {
        Group {
            if let systemImage {
                Label("Disconnect", systemImage: systemImage)
            } else {
                Text("Disconnect")
            }
        }
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.black.opacity(0.85))
        .frame(maxWidth: .infinity)
        .frame(height: 46)
        .background(ColorPalette.danger, in: Capsule())
        .contentShape(Capsule())
    }
}
