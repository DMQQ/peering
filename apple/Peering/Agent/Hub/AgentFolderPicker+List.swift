import PeeringKit
import RemoteCore
import SwiftUI

extension AgentFolderPicker {
    var list: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 0) {
                waitingNote
                if isMoving {
                    Color.clear.frame(height: 1)
                } else {
                    failureNote
                    if isAtHome, !recents.isEmpty {
                        recentSection
                        Controls.divider.padding(.top, 14)
                    }
                    FolderRows(entries: folders, parent: parentPath, openParent: { open($0) }) { row($0) }
                    emptyNote
                    footer
                }
            }
            .folderFade(of: folder, awaitsListing: isMoving)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private var waitingNote: some View {
        if awaiting, let note = model.agentPicker.waitingNote {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "desktopcomputer")
                    .foregroundStyle(.secondary)
                Text(note)
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            Controls.divider
        }
    }

    @ViewBuilder
    private var failureNote: some View {
        if let failure = picker.failure {
            Text(failure)
                .font(.footnote)
                .foregroundStyle(ColorPalette.danger)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            Controls.divider
        }
    }

    @ViewBuilder
    private var emptyNote: some View {
        if folders.isEmpty, !picker.isLoading {
            Text(query.isEmpty
                ? "This folder has no folders inside it."
                : "No folder here matches \u{201C}\(query)\u{201D}.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.5))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    private var footer: some View {
        Text(verbatim: picker.path ?? "")
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.tertiary)
            .lineLimit(1)
            .truncationMode(.head)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 14)
        Text("The agent can read and change files in the folder you choose.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 2)
            .padding(.bottom, 14)
    }

    private func row(_ entry: RemoteDirectoryEntry) -> some View {
        Button {
            guard let path = picker.path else { return }
            open(childPath(entry.name, of: path))
        } label: {
            FileEntryRow(
                symbol: entry.isSymlink ? "folder.badge.questionmark" : "folder.fill",
                tint: ColorPalette.accent,
                name: entry.name,
                secondary: Text(entry.isSymlink ? "Folder, through a link" : "Folder").font(.caption),
                chevron: .right
            )
        }
        .buttonStyle(.plain)
    }

    private var recentSection: some View {
        VStack(spacing: 0) {
            HStack {
                Controls.sectionLabel("Recent folders", systemImage: "clock.arrow.circlepath")
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 6)
            ForEach(Array(recents.enumerated()), id: \.element.path) { index, entry in
                if index > 0 { Controls.divider }
                Button {
                    pick(entry.path)
                } label: {
                    HStack(spacing: 11) {
                        Controls.icon("clock.arrow.circlepath")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.path)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(ColorPalette.ink)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text("Work here again")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 10)
                        Image(systemName: "arrow.turn.down.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var folders: [RemoteDirectoryEntry] {
        picker.entries
            .filter(\.isDirectory)
            .filter { showsHiddenFolders || !$0.name.hasPrefix(".") }
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
    }

    private var recents: [AgentFolderHistory.Entry] {
        Array(AgentFolderHistory.load().filter { $0.agentID == agentID && $0.path != picker.path }.prefix(3))
    }

    private var parentPath: String? {
        // Nothing above the user's home is offered: the root and /Users are not places anyone picks a working folder.
        isAtHome ? nil : AgentFolderPath.parent(of: picker.path)
    }

    var isAtHome: Bool {
        picker.path == picker.startPath
    }
}
