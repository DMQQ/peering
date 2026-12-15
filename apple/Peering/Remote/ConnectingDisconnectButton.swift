import SwiftUI

/// A way out for someone who changed their mind, in view from the first second of a connection and not only once the attempt turns slow.
struct ConnectingDisconnectButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Disconnect")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .glassSurface(in: Capsule(), interactive: true, tint: ColorPalette.danger)
                .contentShape(Capsule())
        }
        .buttonStyle(RailButtonStyle(scale: 0.96))
        .padding(.horizontal, 40)
        .padding(.bottom, 24)
        .transition(.opacity)
    }
}
