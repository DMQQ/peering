import SwiftUI

/// Filters a History list as the person types.
struct HistorySearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.4))
            TextField("Search history", text: $text)
                .font(.system(size: 14))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.4))
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.white.opacity(0.12))
        }
    }
}

struct HistoryNoMatches: View {
    var body: some View {
        Text("Nothing in History matches")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
    }
}

#if DEBUG
#Preview("History search, empty") {
    @Previewable @State var text = ""
    HistorySearchField(text: $text)
        .padding(16)
        .background(ColorPalette.backdrop)
}

#Preview("History search, typed") {
    @Previewable @State var text = "docker"
    HistorySearchField(text: $text)
        .padding(16)
        .background(ColorPalette.backdrop)
}

#Preview("History, no matches", traits: .sizeThatFitsLayout) {
    HistoryNoMatches()
        .padding(16)
        .background(ColorPalette.backdrop)
}
#endif
