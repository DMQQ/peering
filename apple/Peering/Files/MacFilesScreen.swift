import PeeringKit
import RemoteCore
import SwiftUI

/// The Mac's folders with no shell: the same browser as the terminal's, on a browsing scope. No shell keys or Run button, since there is no shell.
/// In the hub's Files tab a folder opens in place and only a file opens a page of its own, the preview. As a page on the stack (`embedded` false) it is one page per folder, so the swipe back is one level up. A screen with no path of its own opens where the Mac last left it.
struct MacFilesScreen: View {
    let path: String?
    /// Living inside the hub's Files tab, which owns the title, the back button and the way out.
    var embedded = false
    /// Opens a folder as a new page. Only a screen that is itself a stacked page needs one; an embedded one navigates in place.
    var push: ((String) -> Void)?
    let close: () -> Void
    let preview: (String) -> Void
    /// Choosing something to bring to this phone: a file opens its preview, which offers the download, and nothing on the Mac can be made, renamed, deleted or uploaded to.
    var picksToSave = false
    /// What the hub's + asks of this page while it is the Files tab.
    var command: Binding<FilesCommand?>?
    /// Room kept clear at the top for a bar the list scrolls under.
    var topClearance: CGFloat = 0
    /// How far the embedded list has scrolled, which the hub's bar follows.
    var scrollOffset: Binding<CGFloat>?
    /// Set when the sheet is choosing a destination: the top bar then carries this blue action in place of Done.
    var destinationAction: DestinationAction?

    @Environment(SessionModel.self) var model

    @State var showsHiddenFiles = false
    @State private var restoredPath: String?
    /// The folder shown when this screen has no path of its own: where it opened, then wherever the person has navigated in place. Kept here so pages pushed above it do not drag it along through the shared browser path.
    @State private var home: String?

    private var shownPath: String? { path ?? home }

    /// Nothing above the user's own folder is offered.
    private var floor: String? { AgentFolderPath.userHome(containing: shownPath ?? model.browserPath) }

    var body: some View {
        Group {
            if let id = model.browserID {
                content(id)
                    .downloadShareSheet(sessionID: id)
            } else {
                Text("Not connected to a Mac.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .pageBackdrop(isPushed: path != nil)
        .modifier(PushedFolderChrome(enabled: !embedded, path: shownPath, floor: floor, push: { push?($0) }, close: close, destinationAction: destinationAction))
        // Keyed to the connection as well: a page built before the Mac was ready asked for nothing, and nothing else would ever ask, which left the tab blank.
        // And to the session being ready: the id exists from the first frame of a dial, and a listing sent before the handshake ends goes nowhere while the page waits on it for good.
        .task(id: listingKey) {
            guard let id = model.browserID, model.phase == .ready else { return }
            // The scope first: the Mac keeps one only for the connection that made it, and the listing that follows travels after it on the same connection.
            model.openFileScope()
            model.clearTransferFailures(sessionID: id)
            if let path {
                model.setBrowserPath(path)
                model.listDirectory(path, sessionID: id)
                return
            }
            if home == nil {
                home = model.browserPath
                if home == nil, let saved = model.rememberedFilesFolder {
                    restoredPath = saved
                    home = saved
                    model.setBrowserPath(saved)
                }
            }
            model.listDirectory(home, sessionID: id)
        }
        .onChange(of: model.browserPath) { _, new in
            if path == nil, home == nil { home = new }
        }
        // A remembered folder that is gone, renamed or no longer readable falls back to the home folder instead of leaving the browser on an error.
        .onChange(of: restoredFailure) { _, failure in
            guard failure != nil, let id = model.browserID else { return }
            restoredPath = nil
            home = nil
            model.forgetFilesFolder()
            model.setBrowserPath(nil)
            model.listDirectory(nil, sessionID: id)
        }
    }

    private var listingKey: String {
        "\(model.browserID?.uuidString ?? "none")-\(model.phase == .ready)"
    }

    private var restoredFailure: String? {
        guard path == nil, let id = model.browserID, let restoredPath, home == restoredPath else { return nil }
        return model.browseFailure(restoredPath, sessionID: id)
    }

    @ViewBuilder
    private func content(_ id: UUID) -> some View {
        VStack(spacing: 0) {
            FileBrowserPanel(
                path: model.browserPath,
                directory: model.directory(shownPath, sessionID: id),
                isLoading: model.isLoadingDirectory(shownPath, sessionID: id),
                failure: model.downloadFailure(sessionID: id)
                    ?? model.uploadFailure(sessionID: id)
                    ?? model.browseFailure(shownPath, sessionID: id),
                showsHidden: showsHiddenFiles,
                onToggleHidden: { showsHiddenFiles.toggle() },
                showsBreadcrumbs: false,
                showsTechnicalDetail: false,
                // The Mac blocks inside the listing call while macOS shows a Files-and-Folders prompt, and nothing of that reaches this phone, so the wait says what it is probably waiting for.
                waitingHint: String(localized: "Your Mac is probably asking whether Peering may open this folder. That is a normal macOS question, asked once per folder. Choose Allow on the Mac and the list appears here. Peering only reads folders you open from here."),
                onOpen: { open($0, in: id) },
                onNavigate: { navigate(to: $0, in: id) },
                floor: floor,
                onRevealPath: nil,
                onReload: {
                    model.clearTransferFailures(sessionID: id)
                    model.listDirectory(shownPath, sessionID: id)
                },
                onUpload: { model.uploadFile($0, sessionID: id) },
                onUploadItems: { model.uploadItems($0, sessionID: id) },
                onDownload: { entry in
                    let target = childPath(entry.name, of: shownPath)
                    if entry.isDirectory {
                        model.downloadFolder(target, sessionID: id)
                    } else {
                        model.downloadFile(target, sessionID: id)
                    }
                },
                peek: { entry in
                    // Given the model explicitly: a context menu's preview is hosted outside this view's hierarchy.
                    AnyView(MacFilePeek(entry: entry, path: childPath(entry.name, of: shownPath), sessionID: id).environment(model))
                },
                onUploadInto: { model.uploadItems($0, toFolder: $1, sessionID: id) },
                onRun: nil,
                deleteHint: String(localized: "It can be put back from the Trash on your Mac."),
                onCreate: canMake
                    ? { model.createEntry($0, kind: $1, in: folder, sessionID: id) }
                    : nil,
                onRename: canMake
                    ? { model.renameEntry($0, to: $1, in: folder, sessionID: id) }
                    : nil,
                onDelete: canMake
                    ? { model.deleteEntry($0, in: folder, sessionID: id) }
                    : nil,
                isChanging: model.isChangingFile(sessionID: id),
                changeFailure: model.changeFailure(sessionID: id),
                searchOnTop: embedded,
                command: command,
                bottomClearance: embedded ? 96 : 0,
                topClearance: topClearance,
                largeTitle: embedded ? FolderTopBar.title(of: shownPath, floor: floor) : nil,
                goUp: embedded ? upAction(id) : nil,
                scrollOffset: scrollOffset
            )
        }
    }

    private var canMake: Bool { shownPath != nil && !picksToSave }

    private var folder: String { shownPath ?? "" }

    private func open(_ entry: RemoteDirectoryEntry, in id: UUID) {
        let path = childPath(entry.name, of: shownPath)
        if entry.isDirectory {
            navigate(to: path, in: id)
        } else {
            preview(path)
        }
    }

    /// In place when embedded: the list below changes folder and nothing is pushed.
    private func navigate(to target: String, in id: UUID) {
        guard embedded else {
            push?(target)
            return
        }
        home = target
        model.setBrowserPath(target)
        model.listDirectory(target, sessionID: id)
    }
}

/// The title, parent-folder menu, back button and Done of a folder page pushed on the stack.
private struct PushedFolderChrome: ViewModifier {
    let enabled: Bool
    let path: String?
    let floor: String?
    let push: (String) -> Void
    let close: () -> Void
    let destinationAction: DestinationAction?

    func body(content: Content) -> some View {
        if enabled {
            content
                .navigationTitle(FolderTopBar.title(of: path, floor: floor))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        VStack(spacing: 1) {
                            Text(FolderTopBar.title(of: path, floor: floor))
                                .font(.headline)
                                .lineLimit(1)
                            if let trail = FolderTopBar.trail(of: path, floor: floor) {
                                Text(trail)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.head)
                            }
                        }
                    }
                }
                .ancestorsMenu(of: path, floor: floor) { push($0) }
                .folderBackButton(of: path, floor: floor) { push($0) }
                .pageToolbarBackground()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        if let destinationAction {
                            Button(destinationAction.title, action: destinationAction.perform)
                                .sheetPrimaryAction(isAvailable: destinationAction.isAvailable)
                        } else {
                            Button(String(localized: "Done"), action: close)
                        }
                    }
                }
        } else {
            content
        }
    }
}

#if DEBUG
#Preview("Not connected to a Mac") {
    MacFilesScreen(path: nil, close: {}, preview: { _ in })
        .previewEnvironment(.noMacs)
}
#endif

extension MacFilesScreen {
    /// The folder above the one on screen, or nil at the home folder, which has nothing above it to offer.
    fileprivate func upAction(_ id: UUID) -> HubLargeTitle.Up? {
        guard let path = shownPath, path.hasPrefix("/"), path != "/", path != floor else { return nil }
        let parent = (path as NSString).deletingLastPathComponent
        let target = parent.isEmpty ? "/" : parent
        return HubLargeTitle.Up(title: FolderTopBar.title(of: target, floor: floor)) { navigate(to: target, in: id) }
    }
}
