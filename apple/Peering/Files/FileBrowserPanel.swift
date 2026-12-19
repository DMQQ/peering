import RemoteCore
import SwiftUI
import UniformTypeIdentifiers
import PeeringKit
import os

/// A folder on the Mac, as a list. Draws what it is given and asks for nothing: every tap is a callback, and ``TerminalScreen`` owns the session, path and cache, so one view serves both browsers. Drawn on the terminal's own black because it is what the terminal shows instead of its output.
struct FileBrowserPanel: View {
    let path: String?
    let directory: RemoteDirectory?
    let isLoading: Bool
    let failure: String?
    let showsHidden: Bool

    /// Where the hidden-files switch lives: in the bottom bar with the search. Nil leaves the caller to draw its own.
    var onToggleHidden: (() -> Void)?

    /// False where the screen puts the path in its navigation title.
    var showsBreadcrumbs = true

    /// Permission bits, `..` and the raw path are a developer's view; the Mac's Files screens are for everyone and show what Finder would.
    var showsTechnicalDetail = true

    /// Supplied by whoever answers the callbacks: on the Mac a slow read is usually a permission prompt, on a server the network.
    /// `var` rather than `let` for the default: a `let` with an initial value is not part of the memberwise initialiser.
    var waitingHint: String? = nil


    var onOpen: (RemoteDirectoryEntry) -> Void
    var onNavigate: (String) -> Void
    /// The folder the browser may not climb out of; nil leaves it free, as on a server.
    var floor: String?
    /// Optional: the hub's browser has no shell to put a path into.
    var onRevealPath: ((String) -> Void)?
    var onReload: () -> Void

    /// Optional because the button is drawn from whether this is present; nil means a shell that has ended.
    var onUpload: ((URL) -> Void)?

    /// A second hook rather than a wider ``onUpload``: the Mac's browser can take a run of entries, the SFTP one a file at a time. Where it is nil the picker stays single-item rather than offering a selection whose extras would be dropped.
    var onUploadItems: (([URL]) -> Void)?

    /// Long-press on a row: bring it to this phone, a folder as a zip. Absent where the caller cannot (an SFTP server, an ended shell).
    var onDownload: ((RemoteDirectoryEntry) -> Void)?
    /// What a long press on a file shows above its menu. Nil for no preview.
    var peek: ((RemoteDirectoryEntry) -> AnyView)? = nil

    /// Long-press on a folder: send items into that folder rather than the one being shown.
    var onUploadInto: (([URL], String) -> Void)?

    /// Called only after the user has confirmed, and the confirmation lives here, in the one place both browsers go through, since a guard a caller can forget is not a guard.
    var onRun: ((RemoteDirectoryEntry) -> Void)?

    /// Supplied by the caller: the Mac moves things to the Trash (recoverable), an SFTP server deletes them outright.
    var deleteHint: String = String(localized: "This cannot be undone.")

    /// The three below are one capability and are passed (or absent) together.
    var onCreate: ((String, RemoteEntryKind) -> Void)?
    var onRename: ((RemoteDirectoryEntry, String) -> Void)?
    /// Called only after the user has confirmed; the confirmation lives here for the reason given on ``onRun``.
    var onDelete: ((RemoteDirectoryEntry) -> Void)?

    /// A disabled control rather than a spinner: the machine answers a change by naming the path, so two in flight would match two answers to one remembered request.
    var isChanging: Bool = false

    /// Above the list rather than replacing it, unlike ``failure``: the folder is fine and the row to retry is still on screen.
    var changeFailure: String? = nil

    /// A strip kept above the search field, so the field stays the bottom-most thing as on every other screen.
    var aboveSearch: AnyView?

    /// The search field and its controls under the header instead of floating at the bottom, for a page whose bottom edge belongs to a tab strip.
    var searchOnTop = false

    /// Asked of the page from outside, by the hub's + button. Cleared once taken.
    var command: Binding<FilesCommand?>?

    /// Room kept clear under the last row for a control floating over the page's bottom edge.
    var bottomClearance: CGFloat = 0
    var topClearance: CGFloat = 0

    /// The folder's name as the page's large title, scrolling with the list, for a browser drawn as a hub tab.
    var largeTitle: String?
    var goUp: HubLargeTitle.Up?
    var scrollOffset: Binding<CGFloat>?

    /// The Mac blocks inside the listing call while macOS shows a Files-and-Folders prompt, so a permission question and a slow disk look the same. There is no API to detect the prompt, so this is a delayed guess.
    @State var waitingLongEnough = false

    /// The folder a long-press chose for the next pick of files. Nil sends them to the folder on screen, as the header's button does.
    @State var uploadTarget: String?
    @State var showsReading = false
    @Environment(SessionModel.self) var model

    /// Filtered locally: a round trip per letter would flicker behind the keyboard, and both browsers narrow the same way.
    @State var query = ""
    @State var arrangement = FolderArrangement()
    @State var showsImporter = false
    @State var showsPhotos = false

    @State var pendingRun: RemoteDirectoryEntry?

    @State var pendingCreate: RemoteEntryKind?
    @State var nameDraft = ""

    @State var pendingRename: RemoteDirectoryEntry?
    @State var pendingDelete: RemoteDirectoryEntry?

    @FocusState var searchFocused: Bool

    static let slowReadInterval: Duration = .milliseconds(2500)

    /// Where picked files go: the folder a long-press chose, else the one on screen.
    func deliverUpload(_ urls: [URL]) {
        if let target = uploadTarget, let onUploadInto {
            uploadTarget = nil
            onUploadInto(urls, target)
        } else if let onUploadItems {
            onUploadItems(urls)
        } else if let url = urls.first {
            onUpload?(url)
        }
    }

    /// Not a transition: a leaving view keeps the direction it was drawn with, which made every second move slide the wrong way. This view stays, and is moved aside and eased back, so the direction is the one known at that moment.
    @State private var slide: CGFloat = 0
    @State private var panelWidth: CGFloat = 0
    @State private var barHeight: CGFloat = 0

    private static func depth(of path: String?) -> Int {
        path?.split(separator: "/").count ?? 0
    }

    private func slideIn(from old: String?, to new: String?) {
        guard panelWidth > 0 else { return }
        slide = Self.depth(of: new) >= Self.depth(of: old) ? panelWidth : -panelWidth
        // The next turn of the run loop, so the jump above is drawn before the ease back.
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.28)) { slide = 0 }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                // On the header, not the body: SwiftUI does not reliably honour several alert modifiers on one view (the Run alert is on the body), so one alert per subtree.
                .alert(createTitle, isPresented: Binding(
                    get: { pendingCreate != nil },
                    set: { if !$0 { pendingCreate = nil } }
                )) {
                    TextField("Name", text: $nameDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Cancel", role: .cancel) { pendingCreate = nil }
                    Button("Create") {
                        if let kind = pendingCreate { onCreate?(nameDraft, kind) }
                        pendingCreate = nil
                    }
                } message: {
                    Text("It will be made in \(path ?? String(localized: "this folder")).")
                }
                .alert("Rename", isPresented: Binding(
                    get: { pendingRename != nil },
                    set: { if !$0 { pendingRename = nil } }
                )) {
                    TextField("Name", text: $nameDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Cancel", role: .cancel) { pendingRename = nil }
                    Button("Rename") {
                        if let entry = pendingRename { onRename?(entry, nameDraft) }
                        pendingRename = nil
                    }
                } message: {
                    Text(pendingRename?.name ?? "")
                }
            // The list alone slides, inside its own clip: the search field below stays where it is.
            content
                .refreshable {
                    onReload()
                    // The listing arrives on its own, so the spinner is held a moment to be seen finishing.
                    try? await Task.sleep(for: .milliseconds(700))
                }
                .background(ColorPalette.backdrop)
                .offset(x: slide)
                .opacity(slide == 0 ? 1 : 0.5)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { panelWidth = $0 }
                .clipped()
                // The scroll view's own end is moved up by the bar's height, so the last row can be lifted clear of it while the rows underneath still show through.
                .contentMargins(.bottom, barHeight + bottomClearance, for: .scrollContent)
                .contentMargins(.top, topClearance, for: .scrollContent)
                // An overlay and not a safe-area inset: the inset left a strip of the page's colour under the field, where the other screens have glass floating over the content.
                .overlay(alignment: .bottom) {
                    VStack(spacing: 0) {
                        aboveSearch
                        if !searchOnTop { bottomBar }
                    }
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { barHeight = $0 }
                    .reviewBottomBackdrop()
                }
                .onChange(of: command?.wrappedValue) { _, new in
                    guard let new else { return }
                    run(new)
                    command?.wrappedValue = nil
                }
                .confirmationDialog(
                    deleteTitle,
                    isPresented: Binding(
                        get: { pendingDelete != nil },
                        set: { if !$0 { pendingDelete = nil } }
                    ),
                    titleVisibility: .visible
                ) {
                    Button(deleteButtonTitle, role: .destructive) {
                        if let entry = pendingDelete { onDelete?(entry) }
                        pendingDelete = nil
                    }
                    Button("Cancel", role: .cancel) { pendingDelete = nil }
                } message: {
                    Text(deleteMessage)
                }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Only the thing being uploaded, not the whole Finder tree. Multi-select only where the caller can take more than one, so the app never silently discards a chosen file.
        .fileImporter(
            isPresented: $showsImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: onUploadItems != nil
        ) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            deliverUpload(urls)
        }
        .photoUploadPicker(isPresented: $showsPhotos) { deliverUpload($0) }
        // The drop (an iPad addition) is handled like the picker's result by the caller. Only where the caller can take several, else extra items would vanish.
        .dropDestination(for: URL.self) { urls, _ in
            guard let onUploadItems, !urls.isEmpty else { return false }
            onUploadItems(urls)
            return true
        }
        // Keyed to the wait itself, including one that ends in failure, which has its own message and should not be talked over.
        .task(id: isLoading || directory == nil) {
            waitingLongEnough = false
            showsReading = false
            guard isLoading || directory == nil else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            showsReading = true
            try? await Task.sleep(for: Self.slowReadInterval)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { waitingLongEnough = true }
        }
        // Cleared per folder: a stale filter would hide rows for no visible reason.
        .onChange(of: path) { old, new in
            query = ""
            arrangement.modifiedToday = false
            arrangement.largeOnly = false
            slideIn(from: old, to: new)
        }

        // The one guard between a tap and a program running on the machine, here so neither browser can forget it. Cancel is first with the cancel role; Run is not the default action.
        .alert(
            "Run this file?",
            isPresented: Binding(
                get: { pendingRun != nil },
                set: { if !$0 { pendingRun = nil } }
            ),
            presenting: pendingRun
        ) { entry in
            Button("Cancel", role: .cancel) { pendingRun = nil }
            Button("Run") {
                pendingRun = nil
                onRun?(entry)
            }
        } message: { entry in
            Text(
                """
                \(childPath(entry.name, of: path))

                It will run with your permissions on the machine this folder is on.
                """
            )
        }
    }
}
