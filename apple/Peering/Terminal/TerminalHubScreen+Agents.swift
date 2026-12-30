import PeeringKit
import RemoteCore
import SwiftUI

extension TerminalHubScreen {
    /// Only what the page cannot be silent about: no agent found, or nothing started yet. The agent itself is chosen in the bar.
    @ViewBuilder
    var agentsNotice: some View {
        if !model.isAwaitingAgentList {
            if model.availableAgents.isEmpty {
                HStack(spacing: 12) {
                    IconTile(symbol: "sparkles")
                    Text("No supported agents were found on this Mac. Install one and it will show up here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.top, 20)
            } else if AgentsEmptyState.shows(phoneChatCount: model.agentCards.count, macConversationCount: model.resumableSessions?.count ?? 0) {
                AgentEmptyState()
                    .padding(.top, 20)
            }
        }
    }

    /// What the + opens into when there is more than one agent to start.
    var agentPicker: some View {
        AgentPickerCard(agents: model.availableAgents, status: status(of:), maxHeight: pickerRoom) { agent in
            // Before iOS 26 the card has a hidden copy that hears the same choice.
            guard pickerOpen else { return }
            closeCards()
            begin(agent)
        }
    }

    /// From the bar the card grows out of up to the navigation bar, less the gaps at both ends.
    private var pickerRoom: CGFloat { max(180, hubHeight - 14) }

    private func status(of agent: TerminalAgent) -> AgentCardStatus {
        let chats = model.agentCards.filter { $0.agentID == agent.id && $0.isLive }
        return AgentCardStatus(
            working: chats.filter { $0.state == .working }.count,
            needsYou: chats.filter { $0.state == .awaitingApproval }.count,
            chats: chats.count,
            lastUsed: lastUsedLine(agent)
        )
    }

    private func chatCapable(_ agent: TerminalAgent) -> Bool {
        agent.supportsChat
            && model.activeSession?.hostChatAgents.contains(agent.id) == true
    }

    /// The name of the folder the Files tab is on, and the tab's name elsewhere. The tab's own folder: the Mac's last-left one also moves with every browser opened above the hub.
    var navigationTitleText: String {
        guard tab == .files else { return tab.title }
        return FolderTitle.title(of: filesPlace.folder, floor: AgentFolderPath.userHome(containing: filesPlace.folder))
    }

    func page<Content: View>(_ which: HubTab, @ViewBuilder content: () -> Content) -> some View {
        pageScroll(which, content: content)
    }

    private func pageScroll<Content: View>(_ which: HubTab, @ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HubLargeTitle(text: which.title)
                if isBuilt(which) { content() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
        .onScrollGeometryChange(for: CGFloat.self) { max(0, $0.contentOffset.y + $0.contentInsets.top) } action: { _, offset in
            scroll.offsets[which] = offset
        }
        .hidingTopScrollEdgeEffect()
        .scrollBounceBehavior(.basedOnSize)
        .refreshable { await refresh(which) }
        // Room for the dock, which floats over the pages instead of shrinking them.
        .contentMargins(.bottom, 90, for: .scrollContent)
        .contentMargins(.top, barInset, for: .scrollContent)
        .transaction(value: tab) { $0.animation = nil }
        .environment(\.animationsPaused, tab != which)
        .allowsHitTesting(tab == which)
        .accessibilityHidden(tab != which)
    }

    /// Asks the Mac for the page's list again. The answer arrives on its own, so the spinner is held a moment to be seen finishing.
    private func refresh(_ which: HubTab) async {
        switch which {
        case .agents: model.refreshAgentSessions()
        case .terminals: model.refreshTerminals()
        case .files: break
        }
        try? await Task.sleep(for: .milliseconds(700))
    }

    /// The folder browser draws and scrolls its own list, so it is not wrapped in the pages' scroll view.
    var filesPage: some View {
        MacFilesScreen(
            path: nil,
            embedded: true,
            hubPlace: $filesPlace,
            isFrontTab: tab == .files,
            close: {},
            preview: { path.append(.filePreview($0)) },
            command: $filesCommand,
            topClearance: barInset,
            onScroll: { scroll.offsets[.files] = $0 }
        )
        // The slide's animation stops here: a page laid out inside it grew from a small box.
        .transaction(value: tab) { $0.animation = nil }
        .environment(\.animationsPaused, tab != .files)
        .allowsHitTesting(tab == .files)
        .accessibilityHidden(tab != .files)
    }

    /// The + in the corner: an agent's chat on the Agents page (asking which agent when there is a choice), a new shell on Terminals.
    func addTapped() {
        switch tab {
        case .terminals:
            path.append(.terminalFolder(nil))
        case .agents:
            if model.availableAgents.count == 1, let agent = model.availableAgents.first {
                begin(agent)
            } else {
                withAnimation(MorphingGlassCard<EmptyView, EmptyView>.morph) { pickerOpen = true }
            }
        case .files:
            break
        }
    }

    var showsAddButton: Bool {
        switch tab {
        case .agents: !model.availableAgents.isEmpty
        case .terminals: true
        case .files: false
        }
    }

    private func begin(_ agent: TerminalAgent) {
        if chatCapable(agent) { path.append(.folder(agent, nil)) } else { start(agent) }
    }

    func start(_ agent: TerminalAgent, restarting entry: AgentLaunch? = nil) {
        model.launchAgent(agent, restarting: entry)
        history = AgentHistory.load()
    }

    private func lastUsedLine(_ agent: TerminalAgent) -> String {
        // A chat is recorded by its folder, a terminal launch by its own history: either one is a use.
        let chatDate = AgentFolderHistory.load().first { $0.agentID == agent.id }?.date
        guard let date = [AgentHistory.lastUsed(agentID: agent.id, in: history), chatDate].compactMap({ $0 }).max() else {
            return String(localized: "Never used")
        }
        return String(localized: "Last used \(date.formatted(.relative(presentation: .named)))")
    }
}
