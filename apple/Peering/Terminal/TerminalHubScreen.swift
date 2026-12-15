import PeeringKit
import RemoteCore
import SwiftUI

struct TerminalHubScreen: View {
    @Binding var path: [TerminalFlowStep]
    @Environment(SessionModel.self) var model

    /// Read once the page is up: an initial value here would decode the store on every pass the parent makes over this view.
    @State var history: [AgentLaunch] = []
    /// Bumped when the terminal history is cleared, so the section reads the store again.
    @State var terminalHistoryRevision = 0
    @State var showsHistory = false
    @State var showsTerminalHistory = false
    /// Where the pages sit, in tabs, while a finger is moving them; nil when they rest on `tab`.
    @State var pageProgress: CGFloat?
    @State var stripIsExpanded = false
    @State var asksToDisconnect = false
    @State var pickerOpen = false
    /// A page is built on first visit and kept after: Files lists a folder on the Mac as soon as it appears, and tearing a page down on each switch was the lag.
    @State var visitedTabs: Set<HubTab> = []
    @State var choosing: String?
    @State var tab: HubTab = HubTab(rawValue: UserDefaults.standard.string(forKey: "Peering.hubTab") ?? "") ?? .agents
    /// Both kinds behind one alert: two alerts on one screen means one does not present.
    @State var pendingEnd: PendingEnd?
    @AppStorage("Peering.agentsGuideSeen") var agentsGuideSeen = false
    @AppStorage("Peering.terminalsGuideSeen") var terminalsGuideSeen = false
    @State var renaming: Renaming?
    @State var renameText = ""
    /// False until the Mac has answered and the answer has been given a beat to land, so the page lays out once and not as each part arrives.
    @State var agentsSettled = false

    enum PendingEnd: Equatable {
        case terminal(UUID)
        case chat(UUID)
    }

    enum Renaming: Equatable {
        case terminal(UUID)
        case chat(UUID)
    }

    var body: some View {
        // A visited page stays built. The pages sit side by side and slide with the strip, so a drag on it shows the next screen coming in.
        GeometryReader { geometry in
            HStack(spacing: 0) {
            page(.agents) {
                pageHeading(
                    "Agents",
                    detail: model.agentCards.contains { $0.isLive }
                        ? String(localized: "\(model.agentCards.filter(\.isLive).count) open on your Mac")
                        : String(localized: "Chat with a coding agent on your Mac"),
                    guideSeen: $agentsGuideSeen
                )
                guide(.agents)
                AgentToReviewCard()
                if agentsSettled {
                    chatsSection
                    activeOnMacSection
                    agentsNotice
                    historySection
                } else {
                    AgentsPagePlaceholder()
                }
                AgentRoutinesEntry()
                    .padding(.top, 20)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            page(.terminals) {
                pageHeading(
                    "Terminals",
                    detail: model.shownHostName.map { String(localized: "Shells running on \($0)") }
                        ?? String(localized: "Shells running on your Mac"),
                    guideSeen: $terminalsGuideSeen
                )
                guide(.terminals)
                terminalsSection
                terminalHistorySection
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            Group {
                if isBuilt(.files) { filesPage } else { Color.clear }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            }
            .frame(width: geometry.size.width * 3, height: geometry.size.height, alignment: .leading)
            .offset(x: -geometry.size.width * (pageProgress ?? CGFloat(HubTab.allCases.firstIndex(of: tab) ?? 0)))
            .animation(pageProgress == nil ? .snappy(duration: 0.34) : nil, value: tab)
        }
        .clipped()
        .onChange(of: pageProgress.map { $0 > 0.6 }) { _, near in
            if near == true { visitedTabs.insert(.terminals) }
        }
        .onChange(of: pageProgress.map { $0 > 1.4 }) { _, near in
            if near == true { visitedTabs.insert(.files) }
        }
        .onChange(of: tab) { old, tab in
            visitedTabs.formUnion([old, tab])
            tabChanged(to: tab)
        }
        .analyticsScreen(.terminals)
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle(model.shownHostName ?? String(localized: "Your Mac"))
        .overlay { agentPicker }
        .onChange(of: tab) { _, _ in pickerOpen = false }
        .overlay(alignment: .bottom) { tabSwitcher.reviewBottomBackdrop() }
        .background(ColorPalette.backdrop)
        .terminalEndPrompt(
            name: pendingEndName,
            detail: pendingEndDetail,
            isPresented: Binding(
                get: { pendingEnd != nil },
                set: { if !$0 { pendingEnd = nil } }
            ),
            onEnd: endPending
        )
        .alert("Rename", isPresented: Binding(
            get: { renaming != nil },
            set: { if !$0 { renaming = nil } }
        )) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) { renaming = nil }
            Button("Save") { commitRename() }
        }
        .task { await refreshOnceSettled() }
        .task(id: model.isAwaitingAgentsPage) { await settleAgentsPage() }
        .task(id: tab) { await keepResumableSessionsFresh() }
        .onChange(of: model.agentCards.map(\.id)) { _, _ in model.ensureAgentPreviews() }
    }

    /// Whether a conversation is open on the Mac is the host's guess from when its file was last written, so the list goes stale on its own: asked again while the Agents page is up.
    private func keepResumableSessionsFresh() async {
        guard tab == .agents else { return }
        while !Task.isCancelled {
            do { try await Task.sleep(for: Self.resumableRefresh) } catch { return }
            model.refreshResumableSessions()
        }
    }

    private func settleAgentsPage() async {
        guard !agentsSettled else { return }
        do { try await Task.sleep(for: model.isAwaitingAgentsPage ? Self.settleTimeout : Self.settleHold) } catch { return }
        withAnimation(Self.tabFade) { agentsSettled = true }
    }

    private func tabChanged(to tab: HubTab) {
        UserDefaults.standard.set(tab.rawValue, forKey: "Peering.hubTab")
        let panel: Analytics.Panel
        switch tab {
        case .agents: panel = .agents
        case .terminals: panel = .terminals
        case .files: panel = .files
        }
        Analytics.panelOpened(panel)
    }

    func isBuilt(_ page: HubTab) -> Bool { tab == page || visitedTabs.contains(page) }

    /// The hub is pushed onto the remote screen's stack. Every request below answers by changing observed state, and a re-render in the middle of the slide is the stutter, so they wait for it to land.
    private func refreshOnceSettled() async {
        history = AgentHistory.load()
        do { try await Task.sleep(for: Self.pushSettle) } catch { return }
        model.refreshTerminals()
        model.refreshAgents()
        model.refreshAgentSessions()
        model.refreshResumableSessions()
        model.ensureAgentPreviews()
    }

    // MARK: - Agents

    static let pushSettle = Duration.milliseconds(400)
    static let settleHold = Duration.milliseconds(300)
    /// The answers waited for may never come: the page shows what it has rather than a placeholder for good.
    static let settleTimeout = Duration.seconds(4)
    static let resumableRefresh = Duration.seconds(10)

    /// One fade for the pages, the docks and the Files bar, so a tab change moves everything together.
    static let tabFade = Animation.easeOut(duration: 0.12)
    static let tabFadeOut = Animation.easeOut(duration: 0.08)

    static let pickerSpring = Animation.spring(response: 0.45, dampingFraction: 0.78)
}
