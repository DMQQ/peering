import SwiftUI

/// The one look of Disconnect, shared by the connecting and the reconnecting screens so the two do not drift apart.
struct DisconnectLabel: View {
    var body: some View {
        Label("Disconnect", systemImage: "xmark")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .glassSurface(in: Capsule(), interactive: true, tint: ColorPalette.danger)
            .contentShape(Capsule())
    }
}
