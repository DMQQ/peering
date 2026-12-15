import PeeringKit
import PhotosUI
import RemoteCore
import SwiftUI
import UniformTypeIdentifiers

struct AgentChatScreen: View {
    @State var currentID: UUID

    init(sessionID: UUID) {
        _currentID = State(initialValue: sessionID)
    }

    @Environment(SessionModel.self) var model
    @Environment(\.dismiss) var dismiss
    @Environment(\.watchOnMac) var watchOnMac

    @State var drafts: [UUID: String] = [:]
    @State var dictation = VoiceDictation()
    @State var expansion = ExpansionMemory()
    @State var pendingClose: RemoteAgentSession?
    @State var renamingID: UUID?
    @State var renameText = ""
    @State var answering: AgentApproval?
    @State var openedSubagent: AgentSubagentSelection?
    /// A chat whose history never arrived (the Mac never answered), so it shows as empty instead of loading for ever.
    @State private var gaveUpLoading: UUID?
    @State var typingModelFor: UUID?
    @State var modelText = ""
    @State var showsAttachPicker = false
    @State var showsPhotoPicker = false
    @State var pickedPhoto: PhotosPickerItem?
    @State var attaching: Attachment?
    @State var attached: [UUID: [Attachment]] = [:]
    @State var stickToBottom = true
    @State var resumedChats: Set<UUID> = []
    @FocusState var composerFocused: Bool
    @State var showsUsage = false
    @State var showsPreview = false
    @State var showsChanges = false
    @State var showsSpendingCap = false
    @State var showsSwitcher = false
    @State var tabOrder = AgentTabOrderStore.load()

    var session: RemoteAgentSession? {
        model.agentSessions.first { $0.id == currentID }
    }

    var body: some View {
        Group {
            if let session {
                content(session)
                    // Starting to type is asking to see the end, even from partway up the conversation.
                    .onChange(of: composerFocused) { _, focused in
                        if focused { stickToBottom = true }
                    }
            } else if model.phase != .ready {
                // Opened from a card while the Mac is still being reached: the chat is there once the list arrives.
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ended
            }
        }
        .background(ColorPalette.backdrop)
        .analyticsScreen(.agentChat)
        .navigationTitle(session?.title ?? String(localized: "Chat"))
        .navigationBarTitleDisplayMode(.inline)
        .chatBarBackground()
        .onChange(of: showsSwitcher) { _, shown in
            if shown { AgentSwitcherWindow.shared.show(AnyView(switcher)) } else { AgentSwitcherWindow.shared.hide() }
        }
        // Pinching the chat in opens the tab grid, as pinching a page in does in a browser.
        .simultaneousGesture(MagnifyGesture().onEnded { if $0.magnification < 0.75 { openSwitcher() } })
        .sheet(isPresented: $showsUsage) { AgentUsageSheet(sessionID: currentID).formSheetBackground() }
        .sheet(isPresented: $showsPreview) { AgentPreviewSheet().formSheetBackground() }
        .sheet(isPresented: $showsChanges) { AgentChangesScreen(sessionID: currentID).formSheetBackground() }
        .sheet(isPresented: $showsSpendingCap) { AgentSpendingCapSheet(sessionID: currentID).formSheetBackground() }
        .toolbar {
            ToolbarItem(placement: .principal) {
                if let session {
                    VStack(spacing: 1) {
                        Text(agentName(session))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(ColorPalette.ink)
                            .lineLimit(1)
                        Text(session.directory)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if tabbedSessions.count > 1 { switcherButton }
                if let session { moreMenu(session) }
            }
            // No keyboard accessory bar: with the composer on the bottom safe-area inset the bar's height is counted twice and the field floats a row too high.
        }
        .terminalEndPrompt(
            name: pendingClose?.title ?? "",
            detail: String(localized: "The agent stops working on your Mac. The Mac and the rest of the chats are left alone."),
            isPresented: Binding(
                get: { pendingClose != nil },
                set: { if !$0 { pendingClose = nil } }
            ),
            onEnd: {
                guard let session = pendingClose else { return }
                let remaining = tabbedSessions.map(\.id).filter { $0 != session.id }
                model.endAgentSession(session.id)
                pendingClose = nil
                // Closing another tab leaves this chat open; closing this one moves to a tab still running.
                guard session.id == currentID else { return }
                if let next = remaining.first { currentID = next } else { dismiss() }
            }
        )
        .onAppear {
            model.selectedAgentSessionID = currentID
            model.ensureAgentHistory(currentID)
            model.prefetchAgentChanges(currentID)
            InAppBanner.shared.onScreen = .chat(currentID)
            model.noteOpenedChat(currentID)
            ChatBoardLedger.shared.markSeen(currentID)
            seedDraftIfNew()
        }
        .onChange(of: model.agentCards.first { $0.id == currentID }) { _, _ in
            ChatBoardLedger.shared.markSeen(currentID)
        }
        .onChange(of: session?.transcript.state) { old, new in
            if new == .idle, old == .working { model.prefetchAgentChanges(currentID) }
        }
        .onDisappear {
            InAppBanner.shared.leave(.chat(currentID))
            model.closeAgentSessionIfUnused(currentID)
        }
        .onChange(of: InAppBanner.shared.openRequest) { _, target in
            guard case .chat(let id) = target, id != currentID, model.agentSessions.contains(where: { $0.id == id }) else { return }
            currentID = id
        }
        .onChange(of: currentID) { _, id in
            stickToBottom = true
            model.selectedAgentSessionID = id
            model.ensureAgentHistory(id)
            model.prefetchAgentChanges(id)
            InAppBanner.shared.onScreen = .chat(id)
            ChatBoardLedger.shared.markSeen(id)
        }
        .onChange(of: session?.transcript.pendingApprovals.first?.id, initial: true) { _, id in
            guard let id else {
                answering = nil
                return
            }
            if answering?.id != id, let approval = session?.transcript.pendingApprovals.first {
                answering = approval
            }
        }
        .onChange(of: model.agentSessions.map(\.id)) { _, ids in
            guard !ids.contains(currentID) else { return }
            if let next = ids.first {
                currentID = next
            } else {
                dismiss()
            }
        }
        .alert("Model", isPresented: Binding(
            get: { typingModelFor != nil },
            set: { if !$0 { typingModelFor = nil } }
        )) {
            TextField("Model name", text: $modelText)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            Button("Cancel", role: .cancel) { typingModelFor = nil }
            Button("Use") {
                if let id = typingModelFor {
                    let typed = modelText.trimmingCharacters(in: .whitespacesAndNewlines)
                    model.setAgentModel(typed.isEmpty ? nil : typed, in: id)
                }
                typingModelFor = nil
            }
        } message: {
            Text("Whatever this Mac's agent accepts, exactly as you would type it there.")
        }
        .alert("Rename", isPresented: Binding(
            get: { renamingID != nil },
            set: { if !$0 { renamingID = nil } }
        )) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) { renamingID = nil }
            Button("Save") {
                if let id = renamingID {
                    model.renameAgentSession(id, to: renameText.trimmingCharacters(in: .whitespacesAndNewlines))
                }
                renamingID = nil
            }
        }
    }

    private func agentName(_ session: RemoteAgentSession) -> String {
        TerminalAgent.all.first { $0.id == session.agentID }?.name ?? session.title
    }

    @ViewBuilder
    private func content(_ session: RemoteAgentSession) -> some View {
        ZStack {
            switch AgentChatPhase.of(
                transcriptIsEmpty: session.transcript.isEmpty,
                isLoaded: session.isLoaded,
                gaveUpLoading: gaveUpLoading == session.id
            ) {
            case .loading:
                // The empty placeholder here said the conversation was gone while it was still on its way.
                AgentHistoryLoading()
                    .transition(.opacity)
                    .task(id: session.id) {
                        try? await Task.sleep(for: .seconds(8))
                        if !session.isLoaded { gaveUpLoading = session.id }
                    }
            case .empty:
                emptyChat(session)
                    .transition(.opacity)
            case .conversation:
                AgentChatTranscript(
                    session: session,
                    expansion: expansion,
                    stickToBottom: $stickToBottom,
                    canSend: true,
                    queued: model.agentQueue(for: session.id),
                    unqueue: { model.removeQueuedAgentPrompt(at: $0, in: session.id) },
                    resend: { text in
                        stickToBottom = true
                        model.sendAgentPrompt(text, to: session.id)
                    },
                    cite: { drafts[session.id] = AgentCitation.append($0, to: drafts[session.id] ?? "") },
                    review: { answering = $0 },
                    openSubagent: { openedSubagent = AgentSubagentSelection(id: $0) }
                )
                // A transcript of its own per chat: one shared scroll view kept the last chat's offset, and the jump to the end ran before the new chat had laid out.
                .id(session.id)
                .transition(.opacity)
            }
        }
        .animation(Motion.settle, value: session.transcript.isEmpty)
        .animation(Motion.settle, value: mentionQuery(session) != nil)
        .animation(Motion.settle, value: slashItems(session) != nil)
        .onChange(of: AgentSlash.query(drafts[session.id] ?? "") != nil, initial: true) { _, active in
            guard active, let id = model.browserID else { return }
            for folder in AgentSlash.folders(project: session.directory, agentID: session.agentID) {
                model.listDirectory(folder, sessionID: id)
            }
        }
        .onChange(of: mentionQuery(session)?.folder(in: session.directory), initial: true) { _, folder in
            guard let folder, let id = model.browserID else { return }
            model.listDirectory(folder, sessionID: id)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomBar(session)
                // Swiping the composer up opens the tab grid, where a browser's toolbar opens its tabs.
                .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { drag in
                    if drag.translation.height < -70, abs(drag.translation.width) < 50 { openSwitcher() }
                })
        }
        .chatScrollEdges()
        .onDisappear { dictation.cancel() }
        .photosPicker(isPresented: $showsPhotoPicker, selection: $pickedPhoto, matching: .images)
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            pickedPhoto = nil
            Task { await attachPhoto(item, session: session) }
        }
        .fileImporter(
            isPresented: $showsAttachPicker,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            beginAttachment(url, session: session)
        }
        .onChange(of: attachingOutcome) { _, outcome in
            if let outcome { finishAttachment(outcome) }
        }
        .sheet(item: $openedSubagent) { selection in
            AgentSubagentSheet(sessionID: currentID, selectedCallID: selection.id)
                .presentationDragIndicator(.visible)
                .formSheetBackground()
        }
        .sheet(item: $answering) { approval in
            AgentApprovalSheet(approval: approval, answer: { decision in
                model.respondToAgentApproval(approval.id, decision: decision, in: session.id)
                answering = nil
            }, approvePlan: { acceptEdits in
                model.approveAgentPlan(approval.id, acceptEditsForTurn: acceptEdits, in: session.id)
                answering = nil
            })
            .presentationDragIndicator(.visible)
            .formSheetBackground()
        }
    }
}
