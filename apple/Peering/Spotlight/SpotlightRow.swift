import PeeringKit
import SwiftUI

struct SpotlightRow: View {
    let entry: SpotlightEntry

    var body: some View {
        HStack(spacing: 12) {
            icon.frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.item.title)
                    .font(.body)
                    .lineLimit(1)
                if let subtitle = entry.item.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(ColorPalette.ink)
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var icon: some View {
        if let data = entry.iconPNGData, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: entry.symbol)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 30, height: 30)
                .background(ColorPalette.ink.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}
