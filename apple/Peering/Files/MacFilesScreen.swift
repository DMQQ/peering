import PeeringKit
import RemoteCore
import SwiftUI

/// The Mac's folders with no shell: the same browser as the terminal's, on a browsing scope. No shell keys or Run button, since there is no shell.
/// A folder opens in place and only a file opens a page of its own, the preview. In the hub's Files tab (`embedded`) the hub draws the title and owns the way out; as a page of a stack or a sheet the screen draws its own bar. A screen with no path of its own opens where the Mac last left it.
struct MacFilesScreen: View {
    /// The folder the screen starts in.
    let path: String?
    /// Living inside the hub's Files tab, which owns the title, the back button and the way out.
    var embedded = false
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
    /// The folder on screen once the screen has settled on one: where it opened, then wherever the person has navigated in place. Its own, so a browser opened above it does not drag it along, and what is started here goes to the folder shown here.
    @State private var place = BrowsedFolder()

    private var shownPath: String? { place.folder ?? path }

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
        .pageBackdrop()
        .modifier(FolderPageChrome(enabled: !embedded, path: shownPath, floor: floor, open: { navigate(to: $0) }, close: close, destinationAction: destinationAction))
        // Keyed to the connection as well: a page built before the Mac was ready asked for nothing, and nothing else would ever ask, which left the tab blank.
        // And to the session being ready: the id exists from the first frame of a dial, and a listing sent before the handshake ends goes nowhere while the page waits on it for good.
        .task(id: listingKey) {
            guard let id = model.browserID, model.phase == .ready else { return }
            // The scope first: the Mac keeps one only for the connection that made it, and the listing that follows travels after it on the same connection.
            model.openFileScope()
            model.clearTransferFailures(sessionID: id)
            if place.folder == nil { settleOnStartingFolder() }
            model.listDirectory(place.folder, sessionID: id)
        }
        .onChange(of: model.browserPath) { _, new in
            if path == nil { place.adopt(home: new) }
        }
        // A remembered folder that is gone, renamed or no longer readable falls back to the home folder instead of leaving the browser on an error.
        .onChange(of: restoredFailure) { _, failure in
            guard failure != nil, let id = model.browserID else { return }
            place.fallBackToHome()
            model.forgetFilesFolder()
            model.setBrowserPath(nil)
            model.listDirectory(nil, sessionID: id)
        }
    }

    private var listingKey: String {
        "\(model.browserID?.uuidString ?? "none")-\(model.phase == .ready)"
    }

    private var restoredFailure: String? {
        guard let id = model.browserID, let restored = place.restoredFolder else { return nil }
        return model.browseFailure(restored, sessionID: id)
    }

    /// With no folder to start on, the Mac answers with its home folder, which arrives through the browser path.
    private func settleOnStartingFolder() {
        place.settle(asked: path, lastLeft: model.browserPath, remembered: model.rememberedFilesFolder)
        if let folder = place.folder, folder != model.browserPath { model.setBrowserPath(folder) }
    }

    /// Into the folder this screen shows. The model's own default is the folder its browser was last left on, which a browser opened above this one may have moved.
    private func upload(_ urls: [URL], sessionID id: UUID) {
        guard let folder = shownPath else { return }
        Analytics.featureUsed(.folderUpload)
        model.uploadItems(urls, toFolder: folder, sessionID: id)
    }

    @ViewBuilder
    private func content(_ id: UUID) -> some View {
        VStack(spacing: 0) {
            FileBrowserPanel(
                path: shownPath,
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
                onOpen: { open($0) },
                onNavigate: { navigate(to: $0) },
                floor: floor,
                onRevealPath: nil,
                onReload: {
                    model.clearTransferFailures(sessionID: id)
                    model.listDirectory(shownPath, sessionID: id)
                },
                onUpload: { upload([$0], sessionID: id) },
                onUploadItems: { upload($0, sessionID: id) },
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
                goUp: embedded ? upAction : nil,
                scrollOffset: scrollOffset
            )
        }
    }

    private var canMake: Bool { shownPath != nil && !picksToSave }

    private var folder: String { shownPath ?? "" }

    private func open(_ entry: RemoteDirectoryEntry) {
        let path = childPath(entry.name, of: shownPath)
        if entry.isDirectory {
            navigate(to: path)
        } else {
            preview(path)
        }
    }

    /// In place: the list changes folder and nothing is pushed.
    private func navigate(to target: String) {
        guard let id = model.browserID else { return }
        place.open(target)
        // A failed transfer fills the list's place in every folder, so moving on is also how it is put away.
        model.clearTransferFailures(sessionID: id)
        model.setBrowserPath(target)
        model.listDirectory(target, sessionID: id)
    }

    /// The folder above the one on screen, or nil at the home folder, which has nothing above it to offer.
    private var upAction: HubLargeTitle.Up? {
        guard let parent = AgentFolderPath.parent(of: shownPath, floor: floor) else { return nil }
        return HubLargeTitle.Up(title: FolderTopBar.title(of: parent, floor: floor)) { navigate(to: parent) }
    }
}

/// The bar of the Files screen where it is a page of its own: the folder's name over its trail, the parent-folder menu, the way up, and Done or the destination's action. All of it follows the folder on screen.
private struct FolderPageChrome: ViewModifier {
    let enabled: Bool
    let path: String?
    let floor: String?
    let open: (String) -> Void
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
                .ancestorsMenu(of: path, floor: floor, open: open)
                .folderBackButton(of: path, floor: floor, openParent: open)
                .pageToolbarBackground()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        if let destinationAction {
                            Button(destinationAction.title) {
                                if let path { destinationAction.perform(path) }
                            }
                            .sheetPrimaryAction(isAvailable: destinationAction.isAvailable && path != nil)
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
