import PeeringKit
import RemoteCore
import SwiftUI

/// The search card over the live screen: a field and grouped results.
struct SpotlightPanel: View {
    /// Shown until something is typed.
    let tiles: AnyView
    /// Found by typing only, being the tiles already on show.
    let commands: [SpotlightEntry]
    let openFile: (RemoteFileMatch) -> Void
    let opening: (OpeningNote?) -> Void
    let close: () -> Void

    @Environment(SessionModel.self) private var model
    @AppStorage("spotlightRecents") private var storedRecents = ""
    @State private var query = ""
    @FocusState private var isTyping: Bool
    @State private var listHeight: CGFloat = 0
    @State private var slidePick = SlidePick()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let tallestList: CGFloat = 420

    var body: some View {
        VStack(spacing: 0) {
            field
            if query.isEmpty {
                tiles
                    .padding(.horizontal, 12)
                    .padding(.bottom, 4)
            }
            results
        }
        .glassSurface(in: RoundedRectangle(cornerRadius: 24, style: .continuous), tint: .black.opacity(0.08))
        .frame(maxWidth: 520)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        // Focused once the card is drawn: bringing up the keyboard blocks long enough to hold back the first frame.
        .task {
            try? await Task.sleep(for: .milliseconds(200))
            isTyping = true
        }
        // Typing is faster than the Mac's index, so the ask waits for a pause.
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(250))
            if !Task.isCancelled { model.searchFiles(query) }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(String(localized: "Search your Mac"), text: $query)
                .focused($isTyping)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.go)
                .onSubmit { if let first = sections(of: entries).first?.items.first { pick(first.id) } }
            Button { if query.isEmpty { close() } else { query = "" } } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(query.isEmpty ? Text("Close") : Text("Clear"))
        }
        .font(.title3)
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 10)
    }

    private var entries: [SpotlightEntry] {
        // Only the answer to what is in the field: an older one would list files that no longer match.
        let files = model.fileSearchQuery == query ? model.fileEntries : []
        return model.spotlightEntries + (query.isEmpty ? [] : commands) + files
    }

    private func sections(of entries: [SpotlightEntry]) -> [SpotlightSection] {
        SpotlightRanking.sections(entries.map(\.item), query: query, recents: recents)
    }

    private var recents: [String] {
        storedRecents.split(separator: "\n").map(String.init)
    }

    private var results: some View {
        let found = entries
        let byID = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let shown = sections(of: found)
        return ScrollView {
            // Not lazy: a lazy stack reports only the rows inside the current height, so the card crept up in steps instead of growing.
            VStack(alignment: .leading, spacing: 2) {
                ForEach(shown, id: \.kind) { section in
                    Text(title(of: section.kind))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 24)
                        .padding(.top, 10)
                    ForEach(section.items) { item in
                        if let entry = byID[item.id] {
                            Button { pick(entry.id) } label: { SpotlightRow(entry: entry) }
                                .buttonStyle(RowPressStyle())
                                .slideTarget(entry.id, on: slidePick) { pick(entry.id) }
                                // The lit row floats inside the card, as a row of the system's context menu does.
                                .padding(.horizontal, 10)
                        }
                    }
                }
                if !query.isEmpty, !model.canSearchFiles, model.hostPlatform == .mac {
                    note(String(localized: "Update Peering on your Mac to search files."))
                } else if !query.isEmpty, shown.isEmpty {
                    note(String(localized: "No results"))
                }
            }
            .padding(.bottom, 8)
            // Only while everything fits: a longer list needs the drag to scroll.
            .simultaneousGesture(slidePick.drag, including: listHeight <= Self.tallestList ? .all : .subviews)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                withAnimation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.14)) { listHeight = height }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        // A scroll view takes all it is offered: capped at what it holds, so two results make a short card.
        .frame(maxHeight: min(listHeight, Self.tallestList))
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
    }

    private func title(of kind: SpotlightItem.Kind?) -> String {
        switch kind {
        case nil: String(localized: "Recent")
        case .apps: String(localized: "Apps")
        case .windows: String(localized: "Windows and desktops")
        case .peering: "Peering"
        case .actions: String(localized: "Actions")
        case .files: String(localized: "Files")
        }
    }

    private func pick(_ id: String) {
        guard let entry = entries.first(where: { $0.id == id }) else { return }
        storedRecents = SpotlightRanking.recording(id, in: recents).joined(separator: "\n")
        close()
        if case .file(let match) = entry.action { return openFile(match) }
        opening(model.openingNote(for: entry))
        model.perform(entry.action)
    }
}
