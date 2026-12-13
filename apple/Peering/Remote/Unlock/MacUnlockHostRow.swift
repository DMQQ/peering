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
                .foregroundStyle(.secondary)
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var status: String {
        switch route {
        case .sameNetwork: return String(localized: "Locked · Same Wi-Fi")
        case .relay: return String(localized: "Locked · Relay")
        }
    }
}

#if DEBUG
#Preview("Same Wi-Fi") {
    MacUnlockHostRow(name: PreviewMacs.studio.name, route: .sameNetwork)
        .padding()
        .background(ColorPalette.backdrop)
        .preferredColorScheme(.dark)
}

#Preview("Over the relay") {
    MacUnlockHostRow(name: PreviewMacs.studio.name, route: .relay)
        .padding()
        .background(ColorPalette.backdrop)
        .preferredColorScheme(.dark)
}

#Preview("Long name") {
    MacUnlockHostRow(name: "Design Team Studio Mac Pro Upstairs", route: .sameNetwork)
        .padding()
        .background(ColorPalette.backdrop)
        .preferredColorScheme(.dark)
}
#endif
