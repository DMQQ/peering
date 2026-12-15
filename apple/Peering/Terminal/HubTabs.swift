import SwiftUI

enum HubTab: String, CaseIterable {
    case agents
    case terminals
    case files
}

/// Tabs over the hub: the agents (chats, launchers, their history), plain shells, and the Mac's folders. Drawn as Safari's tab groups are: a dark track with a glass lens on the selected one, which follows a finger dragged along the strip and settles on the nearest tab.
struct HubTabs: View {
    @Binding var selection: HubTab
    let terminalCount: Int
    let agentCount: Int
    let agentsBusy: Bool
    /// For the navigation bar: shorter, titles only, and no margins of its own.
    var compact = false

    @State private var width: CGFloat = 0
    /// Where the lens is while a finger holds it, nil once it has settled.
    @State private var lensX: CGFloat?

    private static let inset: CGFloat = 4
    private var itemWidth: CGFloat { max(0, width - Self.inset * 2) / CGFloat(HubTab.allCases.count) }
    private var selectedIndex: Int { HubTab.allCases.firstIndex(of: selection) ?? 0 }

    private var scrub: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { drag in
                guard itemWidth > 0 else { return }
                let x = min(max(0, drag.location.x - Self.inset - itemWidth / 2), itemWidth * CGFloat(HubTab.allCases.count - 1))
                lensX = x
                let index = min(HubTab.allCases.count - 1, max(0, Int((x + itemWidth / 2) / itemWidth)))
                if HubTab.allCases[index] != selection { selection = HubTab.allCases[index] }
            }
            .onEnded { _ in withAnimation(.snappy(duration: 0.3)) { lensX = nil } }
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.black.opacity(0.35))
            Capsule().fill(.white.opacity(0.06))
            lens
            HStack(spacing: 0) {
                tab(.agents, title: "Agents", symbol: "sparkles", count: agentCount, busy: agentsBusy)
                tab(.terminals, title: "Terminals", symbol: "terminal", count: terminalCount, busy: false)
                tab(.files, title: "Files", symbol: "folder", count: 0, busy: false)
            }
            .padding(.horizontal, Self.inset)
        }
        .frame(height: compact ? 38 : 56)
        .overlay(Capsule().strokeBorder(.white.opacity(0.1)))
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .simultaneousGesture(scrub)
        .padding(.horizontal, compact ? 0 : 16)
        .padding(.top, compact ? 0 : 4)
        .padding(.bottom, compact ? 0 : 6)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private var lens: some View {
        Capsule()
            .fill(.white.opacity(0.001))
            .glassSurface(in: Capsule(), interactive: true, tint: .white.opacity(0.12))
            .frame(width: itemWidth, height: (compact ? 38 : 56) - Self.inset * 2)
            .offset(x: Self.inset + (lensX ?? itemWidth * CGFloat(selectedIndex)))
            .animation(lensX == nil ? .snappy(duration: 0.3) : nil, value: selection)
    }

    private func tab(_ tab: HubTab, title: LocalizedStringKey, symbol: String, count: Int, busy: Bool) -> some View {
        let selected = selection == tab
        return Button {
            withAnimation(.snappy(duration: 0.3)) { selection = tab }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .symbolEffect(.pulse, isActive: busy)
                Text(title)
                    .font(.system(size: 14.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 6)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(.white.opacity(selected ? 0.25 : 0.14), in: Capsule())
                        .contentTransition(.numericText())
                }
            }
            .foregroundStyle(selected ? Color.white : .white.opacity(0.55))
            .frame(maxWidth: .infinity)
            .frame(maxHeight: .infinity)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

#if DEBUG
#Preview("Hub tabs, terminals selected") {
    @Previewable @State var selection = HubTab.terminals
    HubTabs(selection: $selection, terminalCount: 3, agentCount: 1, agentsBusy: false)
        .background(ColorPalette.backdrop)
}

#Preview("Hub tabs, agents busy, compact") {
    @Previewable @State var selection = HubTab.agents
    HubTabs(selection: $selection, terminalCount: 0, agentCount: 2, agentsBusy: true, compact: true)
        .background(ColorPalette.backdrop)
}
#endif
