import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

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
    /// The pages' place in tabs. Driven on its own, not read off `tab`, so the slide that finishes a drag is animated whether or not the tab changed.
    @State var pagePosition: CGFloat = CGFloat((HubTab(rawValue: UserDefaults.standard.string(forKey: "Peering.hubTab") ?? "") ?? .agents).index)
    /// How far each page has scrolled, for the bar's blur and inline title.
    @State var scrollOffsets: [HubTab: CGFloat] = [:]
    @State var stripIsExpanded = false
    @State var keyboardIsUp = false
    @State var asksToDisconnect = false
    @State var filesCommand: FilesCommand?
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
            .offset(x: -geometry.size.width * pagePosition)
        }
        .clipped()
        .onChange(of: tab) { old, tab in
            visitedTabs.formUnion([old, tab])
            tabChanged(to: tab)
            if pageProgress == nil { withAnimation(HubTabs.settle) { pagePosition = CGFloat(tab.index) } }
        }
        .analyticsScreen(.terminals)
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(verbatim: navigationTitleText)
                    .font(.headline)
                    .opacity(HubBarBackdrop.inlineTitle(forOffset: scrollOffsets[tab] ?? 0))
            }
            guideButton
        }
        .overlay(alignment: .top) { HubBarBackdrop(offset: scrollOffsets[tab] ?? 0) }
        .task { await buildEveryPage() }
        .onChange(of: pageProgress) { _, progress in
            if let progress {
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { pagePosition = progress }
            } else {
                withAnimation(HubTabs.settle) { pagePosition = CGFloat(tab.index) }
            }
        }
        .overlay { agentPicker }
        .overlay(alignment: .top) {
            if model.isBeingPutBack {
                HubReconnectingPill()
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(HubTabs.settle, value: model.isBeingPutBack)
        .onChange(of: tab) { _, _ in pickerOpen = false }
        .overlay(alignment: .bottom) {
            // Left out while the keyboard is up: the bar would ride on top of it.
            if !keyboardIsUp { tabSwitcher.reviewBottomBackdrop().transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: keyboardIsUp)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardIsUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardIsUp = false }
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

    /// Every page is there once the hub has settled, so a drag toward one shows it and not an empty screen that fills in on release.
    private func buildEveryPage() async {
        do { try await Task.sleep(for: Self.pushSettle) } catch { return }
        visitedTabs = Set(HubTab.allCases)
    }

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
