import SwiftUI

/// Filters at the left, GitHub at the right and the search between them, fixed to the bottom edge where the thumb is. The system search drawer sat under the title and scrolled away with it.
struct AgentChangesBottomBar: View {
    @Binding var search: String
    let filtersAreActive: Bool
    let offersGitHub: Bool
    let showFilters: () -> Void
    let showGitHub: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            roundButton(
                filtersAreActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle",
                label: String(localized: "Filters"),
                action: showFilters
            )
            field
            if offersGitHub {
                roundButton("arrow.triangle.pull", label: String(localized: "GitHub"), action: showGitHub)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(ColorPalette.backdrop.opacity(0.94))
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(String(localized: "Search files"), text: $search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .accessibilityLabel(String(localized: "Clear search"))
            }
        }
        .font(.system(size: 16))
        .padding(.horizontal, 14)
        .frame(height: 44)
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
    }

    private func roundButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .regular))
                .foregroundStyle(ColorPalette.ink)
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                .contentShape(Circle())
        }
        .accessibilityLabel(label)
    }
}
