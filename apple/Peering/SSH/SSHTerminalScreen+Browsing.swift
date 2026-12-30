import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI

extension SSHTerminalScreen {
    // MARK: - Browsing

    private var browsingPath: String? {
        model.browsingPath(for: terminal.id)
    }

    private var folder: String { browsingPath ?? "" }

    private var canMake: Bool { canType && browsingPath != nil }

    /// In place of the terminal, never over it: the log carries the keyboard-focus tap, and the PTY-size reader lives on the log so swapping keeps the change guard a no-op.
    var browsing: some View {
        VStack(spacing: 0) {
            if let preview = model.filePreview, preview.terminalID == terminal.id {
                FilePreviewPanel(
                    preview: preview,
                    failure: model.browseFailure(preview.path, sessionID: terminal.id),
                    isSaving: model.isSavingFile,
                    saveFailure: model.saveFailure,
                    onRevealPath: { reveal($0) },
                    onClose: { model.closePreview() },
                    onSave: { model.saveFile($0, sessionID: terminal.id) }
                )
            } else {
                FileBrowserPanel(
                    path: browsingPath,
                    directory: model.directory(browsingPath, sessionID: terminal.id),
                    isLoading: model.isLoadingDirectory(browsingPath, sessionID: terminal.id),
                    // An ended shell refuses browse requests, so say so rather than spin. An upload failure uses the folder's own failure slot.
                    failure: canType
                        ? (model.uploadFailure
                            ?? model.browseFailure(browsingPath, sessionID: terminal.id))
                        : String(localized: "This shell has ended. Open a new shell to browse the server's files."),
                    showsHidden: showsHiddenFiles,
                    onToggleHidden: { showsHiddenFiles.toggle() },
                    onOpen: { open($0) },
                    onNavigate: { navigate(to: $0) },
                    onRevealPath: { reveal($0) },
                    onReload: {
                        guard canType else { return }
                        model.listDirectory(browsingPath, sessionID: terminal.id)
                    },
                    // Absent while the shell has ended: there is no connection to send anything down.
                    onUpload: canType
                        ? { model.uploadFile($0, sessionID: terminal.id) }
                        : nil,
                    // An account without file transfer gets the dimmed plan-badged button; nil is a shell that has ended, where a run has nothing to type into.
                    onRun: canType ? { run($0) } : nil,
                    // SFTP has no Trash: say so, since Delete on a Mac is recoverable.
                    deleteHint: String(localized: "This cannot be undone on the server."),
                    // Absent until the folder resolves: `.` would be wherever the server started the shell, not the folder on screen.
                    onCreate: canMake
                        ? { model.createEntry($0, kind: $1, in: folder, sessionID: terminal.id) }
                        : nil,
                    onRename: canMake
                        ? { model.renameEntry($0, to: $1, in: folder, sessionID: terminal.id) }
                        : nil,
                    onDelete: canMake
                        ? { model.deleteEntry($0, in: folder, sessionID: terminal.id) }
                        : nil,
                    isChanging: model.shellsChangingFiles.contains(terminal.id),
                    changeFailure: model.changeFailures[terminal.id],
                    aboveSearch: AnyView(browseControls)
                )
            }
        }
    }

    /// The interrupt key is on it because browsing does not stop a runaway command and the key strip is hidden in this mode.
    private var browseControls: some View {
        FileBrowseBar(
            isEnabled: canType,
            onInterrupt: { model.send(Data("\u{03}".utf8), to: terminal) },
            onEscape: { model.send(Data("\u{1B}".utf8), to: terminal) },
            onTab: { model.send(Data("\t".utf8), to: terminal) }
        )
    }

    func toggleBrowsing() {
        isTyping = false
        withAnimation(Motion.tap) { isBrowsing.toggle() }
        if isBrowsing {
            // Asked on every entry since the folder may have changed; not from an ended shell, where the refusal would land on a browser nobody can reload.
            if canType { model.listDirectory(browsingPath, sessionID: terminal.id) }
        } else {
            model.closePreview()
        }
    }

    private func open(_ entry: RemoteDirectoryEntry) {
        let path = childPath(entry.name, of: browsingPath)
        if entry.isDirectory {
            navigate(to: path)
        } else {
            model.previewFile(path, sessionID: terminal.id)
        }
    }

    /// Runs in the current shell: an SSH session here has one shell, so there is no second to open. The panel already holds the confirmation.
    private func run(_ entry: RemoteDirectoryEntry) {
        let path = childPath(entry.name, of: browsingPath)
        model.send(Data((ShellPath.runCommand(for: path) + "\r").utf8), to: terminal)
        withAnimation(Motion.tap) { isBrowsing = false }
    }

    /// The cd goes in as bytes, not through the command field. `cd --` and quoting because a path is data (a folder named `-P` or `; rm -rf ~`).
    private func navigate(to path: String) {
        model.setBrowsingPath(path, for: terminal.id)
        model.listDirectory(path, sessionID: terminal.id)
        model.send(Data("cd -- \(ShellPath.quoted(path))\r".utf8), to: terminal)
    }

    /// Back to the terminal too, with the path on its command line, quoted as it would run.
    private func reveal(_ path: String) {
        withAnimation(Motion.tap) { isBrowsing = false }
        model.closePreview()
        // Typed into the shell without Return, so it can still be edited before it runs.
        model.send(Data(ShellPath.quoted(path).utf8), to: terminal)
        isTyping = true
    }
}
