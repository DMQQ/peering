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

    /// The agents as a panel rising out of the bar, which a menu is too small to be. Always built, so the way out animates as well as the way in: a parent removed with its children never plays their transitions.
    var agentPicker: some View {
        ZStack(alignment: .bottom) {
            if pickerOpen {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .onTapGesture { closePicker() }
                    .transition(.opacity)
            }
            // The column stays while the cards come and go inside it: a card's own transition only plays when its parent is not the thing being removed.
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(Array(model.availableAgents.enumerated()), id: \.element.id) { index, agent in
                            if pickerOpen {
                                pickerCard(agent, index: index)
                                    .transition(Self.cardTransition(index: index, of: model.availableAgents.count))
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    // Resting on the bar when the cards fit, and opening on the first agent when they do not. Never empty: a scroll anchor lost its place as the cards arrived and opened with the first one under the buttons.
                    .frame(maxWidth: .infinity, minHeight: max(0, geometry.size.height - Self.pickerClearance), alignment: .bottom)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
                .hidingTopScrollEdgeEffect()
                .contentMargins(.top, barInset, for: .scrollContent)
                .contentMargins(.bottom, Self.pickerClearance, for: .scrollContent)
                // Under the bar like the pages, so the cards scroll away beneath it instead of being cut below it.
                .padding(.top, -barInset)
                // The scroll view covers the dim, so a tap beside the cards lands here.
                .onTapGesture { closePicker() }
            }
        }
        .allowsHitTesting(pickerOpen)
    }

    /// Room for the bar under the last card.
    private static let pickerClearance: CGFloat = 84

    /// Cards fan up out of the bar nearest first and fold back into it farthest first, so the panel reads as one thing opening and closing from the button.
    private static func cardTransition(index: Int, of count: Int) -> AnyTransition {
        let fromBar = Double(count - 1 - index)
        return .asymmetric(
            insertion: AnyTransition(RisingCard(distance: Int(fromBar)))
                .animation(.spring(response: 0.5, dampingFraction: 0.74).delay(0.04 * fromBar)),
            removal: AnyTransition(RisingCard(distance: Int(fromBar)))
                .animation(.spring(response: 0.34, dampingFraction: 0.9).delay(0.035 * Double(index)))
        )
    }

    func closePicker() {
        withAnimation(Self.pickerSpring) { pickerOpen = false; choosing = nil }
    }

    private func pickerCard(_ agent: TerminalAgent, index: Int) -> some View {
        let chats = model.agentCards.filter { $0.agentID == agent.id && $0.isLive }
        let status = AgentCardStatus(
            working: chats.filter { $0.state == .working }.count,
            needsYou: chats.filter { $0.state == .awaitingApproval }.count,
            chats: chats.count,
            lastUsed: lastUsedLine(agent)
        )
        return AgentHubCard(
            agent: agent,
            status: status,
            index: index,
            isSelected: false,
            select: {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { choosing = agent.id }
                Task {
                    try? await Task.sleep(for: .milliseconds(240))
                    closePicker()
                    begin(agent)
                }
            }
        )
        .scaleEffect(choosing == agent.id ? 1.045 : 1)
        .opacity(choosing != nil && choosing != agent.id ? 0.4 : 1)
        .background(ColorPalette.backdrop, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func chatCapable(_ agent: TerminalAgent) -> Bool {
        agent.supportsChat
            && model.activeSession?.hostChatAgents.contains(agent.id) == true
    }

    /// The help button in the bar's trailing corner. A real toolbar item: anything drawn above this view's own top edge gets no touches.
    var helpButton: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if tab != .files {
                Button { withAnimation(MorphingGlassCard<EmptyView, EmptyView>.morph) { guideIsOpen.toggle() } } label: {
                    Image(systemName: "questionmark")
                }
                .accessibilityLabel(String(localized: "How this page works"))
            }
        }
    }

    /// The guide, bursting open at the top trailing corner, from where the help button is.
    @ViewBuilder
    var helpMorph: some View {
        if tab != .files {
            MorphingGlassCard(
                isOpen: $guideIsOpen,
                anchor: .topTrailing,
                size: 44,
                showsButton: false,
                restingOffset: CGSize(width: 0, height: -46),
                accessibilityLabel: String(localized: "How this page works")
            ) {
                EmptyView()
            } card: {
                guideCard
            }
            .padding(.trailing, 16)
        }
    }

    @ViewBuilder
    private var guideCard: some View {
        switch tab {
        case .agents: HubGuideCard.agents(isInline: false) { closeCards() }
        case .terminals: HubGuideCard.terminals(isInline: false) { closeCards() }
        case .files: EmptyView()
        }
    }

    /// The first time a page is seen its guide opens by itself, so it is found without a button being pressed.
    func openGuideIfUnseen() {
        guard !guideSeen(tab) else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            if !guideSeen(tab) { withAnimation(MorphingGlassCard<EmptyView, EmptyView>.morph) { guideIsOpen = true } }
        }
    }

    func markGuideSeen() {
        switch tab {
        case .agents: agentsGuideSeen = true
        case .terminals: terminalsGuideSeen = true
        case .files: break
        }
    }

    private func guideSeen(_ page: HubTab) -> Bool {
        switch page {
        case .agents: agentsGuideSeen
        case .terminals: terminalsGuideSeen
        case .files: true
        }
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
            scrollOffsets[which] = offset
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
            scrollOffset: Binding(get: { scrollOffsets[.files] ?? 0 }, set: { scrollOffsets[.files] = $0 })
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
            } else if pickerOpen {
                closePicker()
            } else {
                withAnimation(Self.pickerSpring) { pickerOpen = true }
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
