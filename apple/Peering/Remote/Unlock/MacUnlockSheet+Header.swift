import PeeringKit
import SwiftUI

extension MacUnlockSheet {
    var title: String {
        purpose == .unlock ? String(localized: "Unlock your Mac") : String(localized: "Enter your Mac password")
    }

    /// Left-aligned and one block: what is being asked, which Mac, and how it is reached, with room on the right for the close button.
    var header: some View {
        HStack(spacing: 14) {
            Image(systemName: purpose == .unlock ? "lock.fill" : "key.fill")
                .font(.system(size: 22, weight: .semibold))
                .frame(width: 52, height: 52)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .lineLimit(2)
                Text(model.shownHostName ?? String(localized: "This Mac"))
                    .font(.subheadline)
                    .lineLimit(1)
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 44)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var status: String {
        switch (purpose, MacUnlockCopy.route(for: model.connectionPath)) {
        case (.unlock, .sameNetwork): String(localized: "Locked · Same Wi-Fi")
        case (.unlock, .relay): String(localized: "Locked · Relay")
        case (.authorize, .sameNetwork): String(localized: "Password prompt · Same Wi-Fi")
        case (.authorize, .relay): String(localized: "Password prompt · Relay")
        }
    }
}
