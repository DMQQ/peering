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
            VStack(spacing: 10) {
                ForEach(Array(model.availableAgents.enumerated()), id: \.element.id) { index, agent in
                    if pickerOpen {
                        pickerCard(agent, index: index)
                            .transition(Self.cardTransition(index: index, of: model.availableAgents.count))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 84)
        }
        .allowsHitTesting(pickerOpen)
    }

    /// Cards fan up out of the bar nearest first and fold back into it farthest first, so the panel reads as one thing opening and closing from the button.
    private static func cardTransition(index: Int, of count: Int) -> AnyTransition {
        let fromBar = Double(count - 1 - index)
        return .asymmetric(
            insertion: AnyTransition(RisingCard())
                .animation(.spring(response: 0.5, dampingFraction: 0.74).delay(0.04 * fromBar)),
            removal: AnyTransition(RisingCard())
                .animation(.spring(response: 0.34, dampingFraction: 0.9).delay(0.035 * Double(index)))
        )
    }

    private func closePicker() {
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

    func pageHeading(_ title: LocalizedStringKey, detail: String, guideSeen: Binding<Bool>) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(DisplayFont.display(34))
                    .tracking(-0.8)
                    .foregroundStyle(ColorPalette.ink)
                Text(verbatim: detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if guideSeen.wrappedValue {
                Button {
                    withAnimation(Motion.settle) { guideSeen.wrappedValue = false }
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(ColorPalette.ink.opacity(0.6))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("How this page works")
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    /// Shown until it is dismissed once; the heading's help button sets it going again.
    @ViewBuilder
    func guide(_ page: HubTab) -> some View {
        switch page {
        case .agents where !agentsGuideSeen:
            HubGuideCard.agents { withAnimation(Motion.settle) { agentsGuideSeen = true } }
        case .terminals where !terminalsGuideSeen:
            HubGuideCard.terminals { withAnimation(Motion.settle) { terminalsGuideSeen = true } }
        default:
            EmptyView()
        }
    }

    func page<Content: View>(_ which: HubTab, @ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if isBuilt(which) { content() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .scrollBounceBehavior(.basedOnSize)
        // Room for the dock, which floats over the pages instead of shrinking them.
        .contentMargins(.bottom, 12, for: .scrollContent)
        .opacity(tab == which ? 1 : 0)
        .environment(\.animationsPaused, tab != which)
        .allowsHitTesting(tab == which)
        .accessibilityHidden(tab != which)
    }

    /// Safari's bottom bar: a menu on the left, the tab strip in the middle and the + on the right, in blue.
    var tabSwitcher: some View {
        HStack(spacing: 10) {
            disconnectMenu
            Spacer(minLength: 0)
            HubTabs(
                selection: $tab,
                terminalCount: shellCards.filter(\.isRunning).count,
                agentCount: model.agentCards.filter(\.isLive).count,
                agentsBusy: model.agentCards.contains { $0.state == .working }
            )
            Spacer(minLength: 0)
            addButton
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    private var disconnectMenu: some View {
        Menu {
            Button(String(localized: "Disconnect"), systemImage: "power", role: .destructive) { model.disconnect() }
        } label: {
            Image(systemName: "power")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .glassSurface(in: Circle(), interactive: true)
        }
        .accessibilityLabel(String(localized: "Disconnect"))
    }

    @ViewBuilder
    private var addButton: some View {
        if showsAddButton {
            Button(action: addTapped) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(ColorPalette.accent, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tab == .terminals ? String(localized: "New terminal") : String(localized: "New chat"))
            .accessibilityIdentifier("hub-add")
        } else {
            Color.clear.frame(width: 52, height: 52)
        }
    }

    /// The folder browser draws and scrolls its own list, so it is not wrapped in the pages' scroll view.
    var filesPage: some View {
        MacFilesScreen(
            path: nil,
            embedded: true,
            close: {},
            preview: { path.append(.filePreview($0)) }
        )
        // The tab switch animates layout, and a page built mid-switch lays its bottom bar out from the top and slides it down. Only the fade below may animate.
        .transaction { $0.animation = nil }
        .opacity(tab == .files ? 1 : 0)
        .animation(tab == .files ? Self.tabFade : Self.tabFadeOut, value: tab)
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
        guard let date = [AgentHistory.lastUsed(agent, in: history), chatDate].compactMap({ $0 }).max() else {
            return String(localized: "Never used")
        }
        return String(localized: "Last used \(date.formatted(.relative(presentation: .named)))")
    }
}
