import PeeringKit
import SwiftUI

extension MacUnlockSheet {
    var title: String {
        purpose == .unlock ? String(localized: "Unlock your Mac") : String(localized: "Enter your Mac password")
    }

    /// Left-aligned and one block: what is being asked, which Mac, and how it is reached, with room on the right for the close button.
    var header: some View {
        HStack(spacing: 16) {
            Image(systemName: purpose == .unlock ? "lock.fill" : "key.fill")
                .font(.system(size: 26, weight: .semibold))
                .frame(width: 62, height: 62)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 26, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text("\(model.shownHostName ?? String(localized: "This Mac")) · \(status)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 36)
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
