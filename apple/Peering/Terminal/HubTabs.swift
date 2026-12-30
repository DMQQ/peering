import PeeringKit
import SwiftUI

enum HubTab: String, CaseIterable {
    case agents
    case terminals
    case files

    var index: Int { HubTab.allCases.firstIndex(of: self) ?? 0 }

    var symbol: String {
        switch self {
        case .agents: "sparkles"
        case .terminals: "terminal"
        case .files: "folder"
        }
    }

    var title: String {
        switch self {
        case .agents: String(localized: "Agents")
        case .terminals: String(localized: "Terminals")
        case .files: String(localized: "Files")
        }
    }
}

/// Tabs over the hub: the agents (chats, launchers, their history), plain shells, and the Mac's folders. Drawn as Safari 26 draws its tab groups: a compact capsule that shows two tabs at a time, and widens to all three under a finger. The glass bubble stays where it is and the strip of names slides behind it, driving `paging`, which the pages beneath follow so the screens are seen moving.
struct HubTabs: View {
    @Binding var selection: HubTab
    /// Read here and not handed over as a binding: making one reads the value, which had the whole hub rebuilding on every move of the finger.
    let paging: HubPaging
    @Binding var isExpanded: Bool
    let terminalCount: Int
    let agentCount: Int
    let agentsBusy: Bool

    @State private var startPosition: CGFloat?
    @GestureState private var isTouching = false
    @State private var lastTranslation: CGFloat = 0
    @State private var holdTask: Task<Void, Never>?
    /// The first of the two names in view when compact. It stays put until the bubble reaches an edge, so the strip keeps showing where you were instead of starting over at the first tab.
    @State private var windowStart: CGFloat

    init(selection: Binding<HubTab>, paging: HubPaging, isExpanded: Binding<Bool>, terminalCount: Int, agentCount: Int, agentsBusy: Bool) {
        _selection = selection
        self.paging = paging
        _isExpanded = isExpanded
        self.terminalCount = terminalCount
        self.agentCount = agentCount
        self.agentsBusy = agentsBusy
        let index = HubTab.allCases.firstIndex(of: selection.wrappedValue) ?? 0
        _windowStart = State(initialValue: CGFloat(min(index, HubTab.allCases.count - 2)))
    }

    /// Slow enough to be watched, with no bounce, for the pages sliding and the bubble settling.
    static let settle = Animation.smooth(duration: 0.5)
    private static let inset: CGFloat = 4
    private static let height: CGFloat = 52
    private static let itemWidth: CGFloat = 100
    /// How many tab widths of finger travel it takes to cross one tab.
    private static let dragResistance: CGFloat = 1.5
    /// How far, in tabs, a drag or throw must go to carry on to the next tab.
    private static let snapFraction: CGFloat = 0.45
    /// The share of a throw's predicted travel that counts, beside the distance the finger covered.
    private static let momentum: CGFloat = 0.2
    private var count: Int { HubTab.allCases.count }
    private var selectedIndex: Int { HubTab.allCases.firstIndex(of: selection) ?? 0 }
    private var position: CGFloat { paging.progress ?? CGFloat(selectedIndex) }
    private var last: CGFloat { CGFloat(count - 1) }

    /// Where the strip sits behind the bubble, in tabs. Compact keeps two names in view, so it stops one short of the end; widened, the bubble sits in the middle slot of the three.
    private var stripOrigin: CGFloat {
        isExpanded ? position - 1 : visibleStart
    }

    /// The bubble's slot, which moves only in compact mode while the last tab is reached, as the strip has run out.
    private var bubbleSlot: CGFloat {
        isExpanded ? 1 : min(max(position, 0), last) - visibleStart
    }

    /// The strip follows the finger and, on lifting, settles on the tab it was carried to: a short drag or throw moves one tab, a long one several.
    private var pan: some Gesture {
        // Global, because the capsule widens and recentres under the finger, which would move a local origin and jump the pan.
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isTouching) { _, touching, _ in touching = true }
            .onChanged { drag in
                if startPosition == nil {
                    startPosition = position.rounded()
                    holdTask = Task { await expandAfterHold() }
                }
                lastTranslation = drag.translation.width
                guard abs(drag.translation.width) > 4 else { return }
                expand()
                paging.progress = ((startPosition ?? 0) + Self.tabs(travelled: drag.translation.width)).clamped(0, last)
            }
            .onEnded { drag in
                // Where the finger went, with only a little of its momentum: a throw used to carry past the tab that was meant, most of all the middle one.
                let carried = drag.translation.width + (drag.predictedEndTranslation.width - drag.translation.width) * Self.momentum
                settle(travelled: carried)
            }
    }

    /// A touch the system cancelled (a call, a swipe from the edge) ends without `onEnded`; left alone it would keep the old start for the next drag.
    private func settleIfCancelled(touching: Bool) {
        if !touching, startPosition != nil { settle(travelled: lastTranslation) }
    }

    /// Carries the strip on to the tab the drag reached: a short drag or throw moves one tab, a long one several.
    private func settle(travelled width: CGFloat) {
        holdTask?.cancel()
        holdTask = nil
        let start = startPosition ?? position.rounded()
        startPosition = nil
        let tabs = Self.tabs(travelled: width)
        let steps = abs(tabs) >= Self.snapFraction ? max(1, abs(tabs).rounded()) : 0
        let target = Int((start + (tabs < 0 ? -steps : steps)).clamped(0, last))
        withAnimation(HubTabs.settle) {
            selection = HubTab.allCases[target]
            paging.progress = nil
            isExpanded = false
        }
    }

    /// Finger travel as tabs: dragging left moves on.
    private static func tabs(travelled width: CGFloat) -> CGFloat { -width / (itemWidth * dragResistance) }

    /// The window as it must be for this position, worked out in the same pass as the bubble so the names and the bubble move together, not one a frame after the other.
    private var visibleStart: CGFloat {
        TabStripWindow.start(kept: windowStart, bubble: position, count: count)
    }

    private func keepBubbleInWindow() {
        guard paging.progress == nil else { return windowStart = visibleStart }
        let resting = TabStripWindow.resting(kept: windowStart, tab: selectedIndex, count: count)
        if windowStart != resting { withAnimation(HubTabs.settle) { windowStart = resting } }
    }

    private func expandAfterHold() async {
        try? await Task.sleep(for: .milliseconds(220))
        if !Task.isCancelled { expand() }
    }

    private func expand() {
        guard !isExpanded else { return }
        withAnimation(HubTabs.settle) { isExpanded = true }
    }

    var body: some View {
        let slots = CGFloat(isExpanded ? count : 2)
        ZStack(alignment: .leading) {
            Capsule().fill(.black.opacity(0.35))
            Capsule().fill(.white.opacity(0.06))
            bubble
            HStack(spacing: 0) {
                tab(.agents, title: "Agents", count: agentCount, busy: agentsBusy)
                tab(.terminals, title: "Terminals", count: terminalCount, busy: false)
                tab(.files, title: "Files", count: 0, busy: false)
            }
            .frame(width: Self.itemWidth * CGFloat(count), alignment: .leading)
            .offset(x: Self.inset - Self.itemWidth * stripOrigin)
        }
        .frame(width: Self.itemWidth * slots + Self.inset * 2, height: Self.height, alignment: .leading)
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.1)))
        .simultaneousGesture(pan)
        .animation(HubTabs.settle, value: selection)
        .onChange(of: position) { _, _ in keepBubbleInWindow() }
        .onChange(of: isExpanded) { _, _ in keepBubbleInWindow() }
        .onChange(of: isTouching) { _, touching in settleIfCancelled(touching: touching) }
    }

    private var bubble: some View {
        Capsule()
            .fill(.white.opacity(0.001))
            .glassSurface(in: Capsule(), interactive: true, tint: .white.opacity(0.12))
            .frame(width: Self.itemWidth, height: Self.height - Self.inset * 2)
            .offset(x: Self.inset + Self.itemWidth * bubbleSlot)
            // Interactive glass takes the touch, so a drag that starts on the selected tab, where a finger lands first, never reached the pan.
            .allowsHitTesting(false)
    }

    /// Not a `Button`: a button claims a touch that starts on it, so a drag that began on a name never reached the pan.
    private func tab(_ tab: HubTab, title: LocalizedStringKey, count: Int, busy: Bool) -> some View {
        let selected = selection == tab
        return HStack(spacing: 5) {
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .lineLimit(1)
            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 5)
                    .frame(minWidth: 17, minHeight: 17)
                    .background(.white.opacity(selected ? 0.25 : 0.14), in: Capsule())
                    // Never animated on its own: its fill and width followed the selection a beat behind the name and overlapped it while the strip moved.
                    .transaction { $0.animation = nil }
            }
        }
        // One fixed-size unit: a name that rescaled to fit while the strip animated left the badge behind, and the two overlapped mid-move.
        .fixedSize()
        .compositingGroup()
        .symbolEffect(.pulse, isActive: busy)
        .foregroundStyle(selected ? Color.white : .white.opacity(0.55))
        .frame(width: Self.itemWidth, height: Self.height)
        .contentShape(Capsule())
        .onTapGesture { withAnimation(HubTabs.settle) { selection = tab } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { withAnimation(HubTabs.settle) { selection = tab } }
    }
}

#if DEBUG
#Preview("Hub tabs") {
    @Previewable @State var selection = HubTab.terminals
    HubTabs(selection: $selection, paging: HubPaging(tab: .terminals), isExpanded: .constant(false), terminalCount: 3, agentCount: 1, agentsBusy: false)
        .padding()
        .background(ColorPalette.backdrop)
}
#endif

private extension CGFloat {
    func clamped(_ low: CGFloat, _ high: CGFloat) -> CGFloat { Swift.min(Swift.max(self, low), high) }
}
