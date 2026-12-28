import PeeringKit
import RemoteCore
import SwiftUI

/// Choosing the folder an agent or a new terminal works in. One page whose folder changes in place, as the Files browser's does: a tapped folder swaps the list, and the back button goes up one folder until the home folder, where it leaves the picker.
struct AgentFolderPicker: View {
    let title: String
    let agentID: String
    /// The folder the picker opens in. Nil is the Mac's home folder.
    let directory: String?
    let choose: (String?) -> Void

    @Environment(SessionModel.self) var model

    @State private var place = BrowsedFolder()
    /// This page's own listing: the model keeps one, which answers whoever asked last.
    @State private var shown = AgentPickerState()
    @State var awaiting = false
    @State private var hasLoaded = false
    @State var query = ""
    @State private var chosen = false
    @State var showsHiddenFolders = false
    @State private var listPosition = ScrollPosition(edge: .top)
    @FocusState private var searchFocused: Bool

    var picker: AgentPickerState {
        var state = shown
        state.isLoading = awaiting
        return state
    }

    /// The folder on screen, known once the Mac has answered for the first time. It runs ahead of the listing while the Mac answers a move.
    var folder: String? { hasLoaded ? place.folder ?? shown.path : nil }

    /// On the way to a folder whose listing has not arrived: its rows are not drawn yet and it cannot be chosen.
    var isMoving: Bool {
        awaiting && !AgentFolderPath.listing(shown.path, answers: place.folder, home: shown.startPath)
    }

    private func request() {
        awaiting = true
        model.browseAgentFolder(place.folder)
    }

    /// In place: the list changes folder and nothing is pushed.
    func open(_ target: String) {
        place.open(target)
        query = ""
        listPosition.scrollTo(edge: .top)
        request()
    }

    var body: some View {
        list
        .scrollPosition($listPosition)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FolderBrowserBar(
                // The folder's name is the page's title, and beside it a sideways phone cut both words short.
                prompt: String(localized: "Search"),
                location: folder.map { AgentFolderPath.display($0, home: model.agentPicker.startPath) },
                query: $query,
                showsHidden: $showsHiddenFolders,
                isLoading: picker.isLoading,
                searchFocused: $searchFocused
            ) { useButton }
            .reviewBottomBackdrop()
        }
        .ancestorsMenu(of: folder, floor: shown.startPath) { open($0) }
        .folderBackButton(of: folder, floor: shown.startPath) { open($0) }
        .pageBackdrop()
        .navigationTitle(currentName)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            chosen = false
            place.settle(asked: directory, lastLeft: nil, remembered: nil)
            // Another picker may have asked since, and the model holds only the last answer, so this one asks again and shows what it had meanwhile.
            if !hasLoaded || model.agentPicker.path != shown.path { request() }
        }
        .onChange(of: ListingKey(model.agentPicker)) { _, _ in adoptReplyIfItAnswers() }
        // A reply that never arrived, or that was dropped for another request's sake, left this page blank under the app's name until the person went back and tried again.
        .task(id: awaiting) {
            for _ in 0..<3 where awaiting {
                try? await Task.sleep(for: .seconds(3))
                if awaiting { adoptReplyIfItAnswers() }
                if awaiting { request() }
            }
        }
    }

    private func adoptReplyIfItAnswers() {
        let reply = model.agentPicker
        guard awaiting, !reply.isLoading else { return }
        if AgentFolderPath.listing(reply.path, answers: place.folder, home: reply.startPath) {
            shown = reply
            place.adopt(home: reply.path)
        } else if reply.failure != nil {
            // A folder that would not open leaves the picker on the listing it has, with the reason above it.
            if hasLoaded { shown.failure = reply.failure } else { shown = reply }
            if let path = shown.path { place.open(path) }
        } else {
            return
        }
        awaiting = false
        hasLoaded = true
    }

    /// The home folder by what it is, as Files titles it, and not by the account's short name.
    private var currentName: String {
        folder.map { FolderTitle.title(of: $0, floor: shown.startPath) } ?? title
    }

    private var useButton: some View {
        Button {
            pick(picker.path)
        } label: {
            Text("Use")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(ColorPalette.onInk)
                .padding(.horizontal, 22)
                .frame(height: 48)
                .background(Capsule().fill(ColorPalette.ink))
                .contentShape(Capsule())
        }
        .buttonStyle(RailButtonStyle(scale: 0.95))
        .disabled(isMoving)
        .accessibilityLabel(isAtHome ? "Use the home folder" : "Use this folder")
    }

    func pick(_ directory: String?) {
        guard !chosen else { return }
        chosen = true
        choose(directory)
        // A Mac that never answers must not leave this screen unable to choose again.
        Task {
            try? await Task.sleep(for: .seconds(6))
            chosen = false
        }
    }
}

/// A reply for another request can leave `isLoading` false while the path changes under it, so both are watched.
private struct ListingKey: Equatable {
    let path: String?
    let isLoading: Bool
    let failure: String?

    init(_ state: AgentPickerState) {
        path = state.path
        isLoading = state.isLoading
        failure = state.failure
    }
}
