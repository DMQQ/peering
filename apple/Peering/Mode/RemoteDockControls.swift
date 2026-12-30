import PeeringKit
import RemoteCore
import SwiftUI

/// What the trackpad's dock asks for. The dock draws; the dock view acts.
struct RemoteDockControlActions {
    var onKeyboard: () -> Void
    var onDesktops: () -> Void
    var onApps: () -> Void
    var onShortcuts: () -> Void
    var onArrows: () -> Void
    var onKey: (RemoteDockKey) -> Void
}

/// The dock of the trackpad and of both terminals, built as the screen view's is: a glass card of one row of rail buttons that pages sideways.
struct RemoteDockControls: View {
    let items: [RemoteDockItem]
    let openPanel: RemoteDockPanel?
    /// The open panel's contents, drawn as the upper half of the dock's own glass.
    let panel: AnyView?
    let onClosePanel: () -> Void

    @State private var page: Int? = 0

    /// The dock stands in from the sides as far as it stands up from the bottom edge, not from the safe area.
    static let widthFraction: CGFloat = 0.9
    /// What the shut dock takes: the card, the gap and the dots.
    static let restingHeight = ChromeMetrics.dockCollapsedHeight

    var body: some View {
        let topRadius = panel == nil ? cornerRadius : ChromeMetrics.cornerRadius
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: topRadius,
            bottomLeadingRadius: cornerRadius,
            bottomTrailingRadius: cornerRadius,
            topTrailingRadius: topRadius,
            style: .continuous
        )
        return VStack(spacing: ChromeMetrics.dockDotsGap) {
            VStack(spacing: 0) {
                if let panel {
                    panelHandle
                    panel
                        .modifier(RemoteDockPanelHeight(isItsOwn: openPanel == .shortcuts))
                        .id(openPanel)
                        .transition(.blurReplace(.downUp))
                    Rectangle().fill(.white.opacity(0.12)).frame(height: 1)
                }
                card
            }
            .clipShape(shape)
            .background { Color.clear.glassSurface(in: shape) }
        }
        .containerRelativeFrame(.horizontal) { width, _ in width * Self.widthFraction }
    }

    private var panelHandle: some View {
        Capsule()
            .fill(Color.white.opacity(0.32))
            .frame(width: 38, height: 5)
            .frame(maxWidth: .infinity)
            .frame(height: 20)
            .contentShape(Rectangle())
            .onTapGesture(perform: onClosePanel)
            .gesture(DragGesture(minimumDistance: 4).onEnded { drag in
                if drag.translation.height > 40 { onClosePanel() }
            })
            .accessibilityElement()
            .accessibilityLabel(String(localized: "Close panel"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, onClosePanel)
    }

    private var cornerRadius: CGFloat { ChromeMetrics.dockCollapsedRadius }

    private var card: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(Array(sheets.enumerated()), id: \.offset) { index, sheet in
                    row(of: sheet)
                        .containerRelativeFrame(.horizontal)
                        .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .frame(height: ChromeMetrics.buttonHeight)
        .padding(.vertical, ChromeMetrics.railPadding)
        .padding(.horizontal, ChromeMetrics.railSidePadding)
        .frame(height: ChromeMetrics.dockCollapsedHeight)
    }

    private func row(of sheet: [RemoteDockItem]) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<ChromeMetrics.dockColumns, id: \.self) { column in
                if let item = sheet[safe: column] {
                    RemoteDockButton(item: item, openPanel: openPanel)
                } else {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: ChromeMetrics.buttonHeight)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private var sheets: [[RemoteDockItem]] {
        let capacity = ChromeMetrics.dockColumns
        return stride(from: 0, to: items.count, by: capacity).map {
            Array(items[$0 ..< min($0 + capacity, items.count)])
        }
    }
}

struct RemoteDockButton: View {
    let item: RemoteDockItem
    let openPanel: RemoteDockPanel?

    var body: some View {
        let button = RailButton(
            icon: item.icon, label: item.label, spokenLabel: item.spokenLabel,
            selected: item.isOn || (item.panel != nil && item.panel == openPanel), action: item.action)
        if let pad = item.arrowPad {
            button.arrowPadButton(pad)
        } else {
            button
        }
    }
}

/// Lists fill a set part of the screen. The shortcuts are rows of a fixed size: held to that part, they spilled out over the handle and the dock.
private struct RemoteDockPanelHeight: ViewModifier {
    let isItsOwn: Bool

    func body(content: Content) -> some View {
        if isItsOwn {
            content
        } else {
            content.containerRelativeFrame(.vertical) { height, _ in height * 0.45 }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

#if DEBUG
private let previewDockActions = RemoteDockControlActions(
    onKeyboard: {}, onDesktops: {}, onApps: {}, onShortcuts: {}, onArrows: {}, onKey: { _ in }
)

#Preview("Shut, first page") {
    RemoteDockControls(
        items: RemoteDockItem.all(desktops: (count: 4, current: 2), arrows: ArrowPad(), actions: previewDockActions),
        openPanel: nil,
        panel: nil,
        onClosePanel: {}
    )
    .padding()
    .background(ColorPalette.backdrop)
    .preferredColorScheme(.dark)
}

#Preview("Shortcuts panel open") {
    RemoteDockControls(
        items: RemoteDockItem.all(desktops: nil, arrows: ArrowPad(), actions: previewDockActions),
        openPanel: .shortcuts,
        panel: AnyView(RemoteDockShortcutsPanel()),
        onClosePanel: {}
    )
    .padding()
    .background(ColorPalette.backdrop)
    .previewEnvironment(.connected(.lan))
}
#endif
