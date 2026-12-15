import PeeringKit
import RemoteCore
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

    /// What the Mac's dialog says, in its own words, so the password is not given to something unread. Only a Mac that reads the dialog sends it.
    @ViewBuilder
    var promptWords: some View {
        if purpose == .authorize, let words = model.remoteNotice?.promptText {
            Text(verbatim: words)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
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
