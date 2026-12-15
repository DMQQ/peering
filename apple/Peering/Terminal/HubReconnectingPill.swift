import PeeringKit
import SwiftUI

/// Said over every hub tab while the connection is being put back, since only the Mac's picture had a card for it and the lists beneath look alive while nothing reaches the Mac.
struct HubReconnectingPill: View {
    @Environment(SessionModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small).tint(.white)
            Text(model.hostPlatform.adapt(String(localized: "Reconnecting to the Mac")))
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
        .glassSurface(in: Capsule(), tint: ColorPalette.caution)
        .accessibilityElement(children: .combine)
    }
}
