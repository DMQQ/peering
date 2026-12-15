import SwiftUI

enum HubTab: String, CaseIterable {
    case agents
    case terminals
    case files
}

/// Tabs over the hub: the agents (chats, launchers, their history), plain shells, and the Mac's folders. Drawn as Safari 26 draws its tab groups: a compact capsule that shows two at a time, and widens to all of them while a finger is on it. The glass lens on the selected tab follows the finger freely and settles on the nearest tab when it lifts.
struct HubTabs: View {
    @Binding var selection: HubTab
    let terminalCount: Int
    let agentCount: Int
    let agentsBusy: Bool

    @State private var width: CGFloat = 0
    @State private var isExpanded = false
    /// Where the lens is while a finger holds it, nil once it has settled.
    @State private var lensX: CGFloat?
    @State private var holdTask: Task<Void, Never>?

    private static let inset: CGFloat = 4
    private static let height: CGFloat = 52
    private static let compactWidth: CGFloat = 212
    private var count: Int { HubTab.allCases.count }
    private var visibleCount: Int { isExpanded ? count : 2 }
    private var itemWidth: CGFloat { max(0, width - Self.inset * 2) / CGFloat(visibleCount) }
    private var selectedIndex: Int { HubTab.allCases.firstIndex(of: selection) ?? 0 }
    /// The first tab in view: compact shows the selected one and its neighbour.
    private var firstVisible: Int { isExpanded ? 0 : min(selectedIndex, count - 2) }

    private var pan: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                if holdTask == nil { holdTask = Task { await expandAfterHold() } }
                guard abs(drag.translation.width) > 6 || isExpanded else { return }
                expand()
                let overshoot = itemWidth * 0.35
                let x = drag.location.x - Self.inset - itemWidth / 2
                lensX = min(max(-overshoot, x), itemWidth * CGFloat(count - 1) + overshoot)
                let index = min(count - 1, max(0, Int(((lensX ?? 0) + itemWidth / 2) / itemWidth)))
                if HubTab.allCases[index] != selection { selection = HubTab.allCases[index] }
            }
            .onEnded { _ in
                holdTask?.cancel()
                holdTask = nil
                withAnimation(.snappy(duration: 0.32)) {
                    lensX = nil
                    isExpanded = false
                }
            }
    }

    private func expandAfterHold() async {
        try? await Task.sleep(for: .milliseconds(220))
        if !Task.isCancelled { expand() }
    }

    private func expand() {
        guard !isExpanded else { return }
        withAnimation(.snappy(duration: 0.32)) { isExpanded = true }
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.black.opacity(0.35))
            Capsule().fill(.white.opacity(0.06))
            lens
            HStack(spacing: 0) {
                tab(.agents, title: "Agents", count: agentCount, busy: agentsBusy)
                tab(.terminals, title: "Terminals", count: terminalCount, busy: false)
                tab(.files, title: "Files", count: 0, busy: false)
            }
            .frame(width: itemWidth * CGFloat(count), alignment: .leading)
            .offset(x: Self.inset - itemWidth * CGFloat(firstVisible))
        }
        .frame(height: Self.height)
        .frame(maxWidth: isExpanded ? .infinity : Self.compactWidth)
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.1)))
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .simultaneousGesture(pan)
        .animation(.snappy(duration: 0.32), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private var lens: some View {
        Capsule()
            .fill(.white.opacity(0.001))
            .glassSurface(in: Capsule(), interactive: true, tint: .white.opacity(0.12))
            .frame(width: itemWidth, height: Self.height - Self.inset * 2)
            .offset(x: Self.inset + (lensX ?? itemWidth * CGFloat(selectedIndex - firstVisible)))
    }

    private func tab(_ tab: HubTab, title: LocalizedStringKey, count: Int, busy: Bool) -> some View {
        let selected = selection == tab
        return Button {
            withAnimation(.snappy(duration: 0.3)) { selection = tab }
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .symbolEffect(.pulse, isActive: busy)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 5)
                        .frame(minWidth: 17, minHeight: 17)
                        .background(.white.opacity(selected ? 0.25 : 0.14), in: Capsule())
                        .contentTransition(.numericText())
                }
            }
            .foregroundStyle(selected ? Color.white : .white.opacity(0.55))
            .frame(width: itemWidth, height: Self.height)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

#if DEBUG
#Preview("Hub tabs") {
    @Previewable @State var selection = HubTab.terminals
    HubTabs(selection: $selection, terminalCount: 3, agentCount: 1, agentsBusy: false)
        .padding()
        .background(ColorPalette.backdrop)
}
#endif
