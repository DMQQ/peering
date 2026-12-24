import SwiftUI

/// The past chats as cards in a sheet, opened from the History folder card on the Agents page. A card brings its conversation back, after the warning an entry carries when the Mac may still have it open.
struct HistoryFolderSheet: View {
    @Environment(\.dismiss) private var dismiss

    let entries: [HistoryCard.Entry]

    @State private var query = ""
    /// Run once the sheet is gone: a terminal pushed while it was still leaving is the suspected History crash.
    @State private var picked: HistoryCard.Entry?

    private var shown: [HistoryCard.Entry] { entries.filter { $0.matches(query) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if shown.isEmpty {
                        HistoryNoMatches()
                    } else {
                        LazyVGrid(columns: hubTileColumns, spacing: 12) {
                            ForEach(shown) { card($0) }
                        }
                    }
                }
                .padding(16)
            }
            .background(ColorPalette.backdrop)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HistorySearchField(text: $query)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .reviewBottomBackdrop()
            }
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
        .onDisappear { picked?.run() }
    }

    private func card(_ entry: HistoryCard.Entry) -> some View {
        HistoryEntryCard(entry: entry, symbol: entry.symbol) {
            picked = entry
            dismiss()
        }
    }
}

/// One past or open-elsewhere conversation as a card. Where the Mac may still have it open, a tap asks first.
struct HistoryEntryCard: View {
    let entry: HistoryCard.Entry
    let symbol: String
    let run: () -> Void

    @State private var isConfirming = false

    var body: some View {
        Button {
            if entry.confirmation != nil { isConfirming = true } else { run() }
        } label: {
            HubTile(id: UUID(), title: entry.title, isZoomSource: false) {
                HistoryEntryFace(entry: entry)
            } mark: {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
        .confirmationDialog(entry.confirmation?.title ?? "", isPresented: $isConfirming, titleVisibility: .visible) {
            if let confirmation = entry.confirmation {
                Button(confirmation.proceed, action: run)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let confirmation = entry.confirmation { Text(confirmation.message) }
        }
    }
}

private struct HistoryEntryFace: View {
    let entry: HistoryCard.Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: entry.detail)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
            Text(verbatim: entry.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .lineLimit(5)
            Spacer(minLength: 0)
            Text(entry.date, style: .relative)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The History card on the Agents page: how many conversations there are, and the newest few stacked as lines.
struct HistoryFolderCard: View {
    let entries: [HistoryCard.Entry]
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HubTile(id: UUID(), title: String(localized: "History"), isZoomSource: false, faceHeight: 168) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("\(entries.count)")
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(.white.opacity(0.12), in: Capsule())
                    Spacer(minLength: 0)
                    ForEach(entries.prefix(4)) { entry in
                        Text(verbatim: entry.title)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 18)
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } mark: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
        .accessibilityLabel(Text("History, \(entries.count) chats"))
    }
}
