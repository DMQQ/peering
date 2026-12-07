import PeeringKit
import SwiftUI

/// The Mac being unlocked and how this phone reaches it.
struct MacUnlockHostRow: View {
    let name: String
    let route: MacUnlockCopy.Route

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "laptopcomputer")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ColorPalette.ink)
                    .lineLimit(1)
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .cardBackground()
    }

    private var status: String {
        switch route {
        case .sameNetwork: return String(localized: "Locked · Same Wi-Fi")
        case .relay: return String(localized: "Locked · Relay")
        }
    }
}
