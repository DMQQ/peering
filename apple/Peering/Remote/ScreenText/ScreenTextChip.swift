import PeeringKit
import SwiftUI
import UIKit

/// One thing found on the Mac's screen: what kind it is, the text itself, and the ways to take it.
struct ScreenTextChip: View {
    let item: ScreenTextItem
    let isCopied: Bool
    let copy: (ScreenTextItem) -> Void

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                Text(item.value)
                    .font(item.kind == .code ? .body.monospacedDigit().weight(.semibold) : .subheadline)
                    .foregroundStyle(ColorPalette.ink)
                    .lineLimit(item.kind == .error ? 3 : 1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if let url = item.url {
                Button(String(localized: "Open")) { UIApplication.shared.open(url) }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(RailButtonStyle(scale: 0.94))
            }
            Button { copy(item) } label: {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ColorPalette.ink)
                    .frame(width: 32, height: 32)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(RailButtonStyle(scale: 0.9, haptic: true))
            .accessibilityLabel(String(localized: "Copy to iPhone"))
        }
        .padding(10)
        .rowSurface()
        .contentShape(Rectangle())
        .onTapGesture { copy(item) }
    }

    private var symbol: String {
        switch item.kind {
        case .code: "number"
        case .link: "link"
        case .email: "envelope"
        case .path: "folder"
        case .error: "exclamationmark.triangle"
        case .other: "sparkle"
        }
    }

    private var title: String {
        switch item.kind {
        case .code: String(localized: "Code")
        case .link: String(localized: "Link")
        case .email: String(localized: "Email")
        case .path: String(localized: "Path")
        case .error: String(localized: "Error")
        case .other: item.label ?? String(localized: "Found")
        }
    }
}
