import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension View {
    func keyChip() -> some View {
        lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .glassSurface(in: RoundedRectangle(cornerRadius: 9, style: .continuous), interactive: true)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

extension SessionSurface {
    var dockHeight: CGFloat {
        dockCardHeight
    }

    /// One row that pages sideways: there is no taller form to open into.
    var dockCardHeight: CGFloat { ChromeMetrics.dockCollapsedHeight }

    /// Whether the dock is on screen over the foot of the picture: upright only, and away with the keyboard. Its reported frame cannot say, since nothing clears it upright and sideways the same region is the app tray's.
    var showsPortraitDock: Bool {
        !isImmersive && !deviceIsLandscape && !DeviceScene.isBookShaped && !model.showKeyboard
    }

    /// The dock and, when one is open, the panel above it, as one glass surface: the panel is the dock's upper half rather than a second card resting on it.
    /// Erased: the chrome's generic type sits near the stack limit the runtime demangler has, and this subtree is deep enough to tip it over at launch.
    func portraitTray(_ available: CGSize) -> AnyView {
        let width = available.width * ChromeMetrics.dockWidthFraction
        let panelOpen = openPanel != nil
        let topRadius = panelOpen ? ChromeMetrics.panelCornerRadius : dockCornerRadius
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: topRadius,
            bottomLeadingRadius: dockCornerRadius,
            bottomTrailingRadius: dockCornerRadius,
            topTrailingRadius: topRadius,
            style: .continuous
        )
        return AnyView(VStack(spacing: 0) {
            VStack(spacing: 0) {
                if panelOpen {
                    floatingPanel(available, isLandscape: false, connectedWidth: width)
                        // The screen's dim is under the tray, so a held app's card needs its own over the sheet.
                        .overlay {
                            if dockWindowsApp != nil {
                                Color.black.opacity(0.5)
                                    .onTapGesture { dockWindowsApp = nil }
                                    .accessibilityHidden(true)
                            }
                        }
                    Rectangle().fill(.white.opacity(0.12)).frame(width: width, height: 1)
                }
                // The dock's own frame, not the tray's: the tray changes size every frame of a drag, and reporting that wrote to the screen's state each time.
                dockCard(width: width)
                    .chromeTextSize()
                    .reportChromeFrame(.dock, into: $chromeFrames)
                    .zIndex(1)
            }
            .clipShape(shape)
            .background { TrayGlass(drag: panelDragState, topRadius: topRadius, bottomRadius: dockCornerRadius) }

        }
        .frame(width: width)
        .overlay { dockScrollArrows })
    }

    var dockCornerRadius: CGFloat { ChromeMetrics.dockCollapsedRadius }

    private func dockCard(width: CGFloat) -> some View {
        let sheets = dockSheets
        return ScrollView(.horizontal, showsIndicators: false) {
            // Lazy: only the cells on screen are built, where every cell used to be made at connect, under the connecting fade.
            LazyHStack(spacing: 0) {
                // A group to a page, so a swipe lands on whole controls and never between two groups.
                ForEach(sheets) { sheet in
                    dockSheetView(sheet).frame(width: width)
                }
            }
        }
        .scrollTargetBehavior(.paging)
        .scrollBounceBehavior(.basedOnSize)
        .onScrollGeometryChange(for: DockScrollEdges.self) { geometry in
            DockScrollEdges(
                hasMoreBefore: geometry.visibleRect.minX > 2,
                hasMoreAfter: geometry.visibleRect.maxX < geometry.contentSize.width - 2
            )
        } action: { _, new in dockEdges = new }
        .frame(height: ChromeMetrics.buttonHeight)
        .padding(.vertical, ChromeMetrics.railPadding)
        // The height as well as the width, and it is the bar's own number rather than a copy
        // of it: ``dockHeight`` is what the pointer above is placed from, and until this was
        // pinned it was also a number the bar could disagree with. A content-sized bar is
        // only as tall as its contents, and the moment any cell in it is flexible in height
        // the column hands the bar whatever it has going spare, which it did, over the
        // picture, for the whole of the key row's room. Fixed, the two readings of "how
        // tall is the dock" cannot drift.
        .frame(width: width, height: dockCardHeight)
    }

    /// The cells share the page's width, so a page a control short of full has no hole at either end.
    func dockRow<Item: Identifiable, Content: View>(
        _ items: [Item],
        @ViewBuilder item: @escaping (Item) -> Content
    ) -> some View {
        HStack(spacing: 0) {
            ForEach(items) { entry in
                item(entry).frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, ChromeMetrics.railSidePadding)
    }

    /// One column per cell width the dock has, never fewer than an ordinary phone shows, so a phone is unchanged and a tablet or an unfolded foldable fills its width.
    var dockColumnCount: Int {
        let grid = canvasSize.width * ChromeMetrics.dockWidthFraction - 2 * ChromeMetrics.railSidePadding
        let fit = ChromeCapacity.columns(gridWidth: grid, cellWidth: ChromeMetrics.dockCellWidth, atLeast: ChromeMetrics.dockColumns)
        // No wider than the controls there are, or they would huddle at one end of a wide dock.
        return max(ChromeMetrics.dockColumns, min(fit, DockControl.portraitCount))
    }

    /// A display and a mosaic show the whole Mac; a window or an app shows only itself, so anything that opens over the desktop is lost in it.
    var streamsOneWindowOrApp: Bool {
        guard let id = model.activeSourceID, !model.isShowingMosaic,
              let kind = model.catalog?.all.first(where: { $0.id == id })?.kind else { return false }
        return kind != .display
    }

    var dockLayout: DockLayout { DockLayoutCache.layout(storedDockLayout) }

    var dockSheets: [DockSheet] {
        let layout = dockLayout
        let appPages = dockAppSheets(columns: dockColumnCount)
        // The apps page already has Apps and Keyboard, so the controls do not offer them a second time.
        let repeated: Set<DockControl> = appPages.isEmpty ? [] : [.sources, .keys]
        let hidden = (streamsOneWindowOrApp ? DockControl.needsWholeScreen : []).union(repeated)
        let builtIn = DockControl.portraitGroups.flatMap { $0 }.map(\.id)
        var controls = layout.arranged(builtIn).compactMap { id in
            if let control = DockControl(rawValue: id) { return hidden.contains(control) ? nil : DockItem.control(control) }
            return layout.shortcut(id).map(dockShortcut)
        }
        // What the app on screen offers follows the first tools, one swipe away rather than behind every other control.
        if layout.showsAppActions, let profile = activeApplicationProfile {
            let actions = profile.actions.map { action in
                DockItem.action(QuickAction(chord: action.title, label: action.label, accessibilityLabel: action.detail) {
                    sendKey(keyCode: action.keyCode, modifiers: action.modifiers)
                })
            }
            let tools = DockControl.portraitGroups[0].filter { !hidden.contains($0) }.count
            controls.insert(contentsOf: actions, at: min(tools, controls.count))
        }
        let pages = DockPaging.pages(of: controls, size: dockColumnCount).enumerated().map { index, items in
            DockSheet(id: "controls-\(index)", items: items)
        }
        return appPages + pages
    }

    private func dockShortcut(_ shortcut: DockLayout.Shortcut) -> DockItem {
        let chord = KeyChoice.chord(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
        return .action(QuickAction(chord: chord, label: shortcut.label, accessibilityLabel: shortcut.label) {
            sendKey(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
        })
    }

    @ViewBuilder
    func dockSheetView(_ sheet: DockSheet) -> some View {
        if !sheet.apps.isEmpty {
            dockRow(dockAppCells(sheet.apps)) { dockAppCellView($0) }
        } else {
            dockRow(sheet.items) { entry in
                switch entry {
                case .control(let control):
                    dockControlView(control)
                case .action(let edit):
                    ShortcutRailButton(
                        chord: edit.chord,
                        label: edit.label,
                        accessibilityLabel: edit.accessibilityLabel,
                        action: edit.action
                    )
                }
            }
        }
    }

    @ViewBuilder
    func dockControlView(_ control: DockControl) -> some View {
        switch control {
        case .sources: sourcesButton
        case .keys: keysButton
        case .shortcuts: shortcutsButton
        case .trackpad: trackpadButton
        case .clipboard: clipboardButton
        case .files: filesButton
        case .escape: escapeButton
        case .tab: tabButton
        case .missionControl: missionControlButton
        case .enter: RailButton(icon: "return", label: String(localized: "Return")) { sendKey(keyCode: MacKeyCode.returnKey) }
        case .up: RailButton(icon: "chevron.up", label: String(localized: "Up")) { sendKey(keyCode: MacKeyCode.up) }
        case .down: RailButton(icon: "chevron.down", label: String(localized: "Down")) { sendKey(keyCode: MacKeyCode.down) }
        case .left: RailButton(icon: "chevron.left", label: String(localized: "Left")) { sendKey(keyCode: MacKeyCode.left) }
        case .right: RailButton(icon: "chevron.right", label: String(localized: "Right")) { sendKey(keyCode: MacKeyCode.right) }
        case .delete: RailButton(icon: "delete.backward", label: String(localized: "Delete")) { model.handleBackspace() }
        }
    }

}

extension SessionSurface {
    /// An arrow at each edge the dock still runs on past, drawn over the tray so it keeps its height and no label is covered.
    @ViewBuilder
    var dockScrollArrows: some View {
        if dockEdges.hasMoreBefore || dockEdges.hasMoreAfter {
            HStack {
                dockEdgeFade(.leading, isShown: dockEdges.hasMoreBefore) { ScrollChevron(symbol: "chevron.compact.left", isShown: dockEdges.hasMoreBefore) }
                Spacer(minLength: 0)
                dockEdgeFade(.trailing, isShown: dockEdges.hasMoreAfter) { ScrollChevron(symbol: "chevron.compact.right", isShown: dockEdges.hasMoreAfter) }
            }
            .clipShape(RoundedRectangle(cornerRadius: dockCornerRadius, style: .continuous))
            .frame(height: ChromeMetrics.dockCollapsedHeight)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .animation(Motion.tap, value: dockEdges)
        }
    }
}

struct DockScrollEdges: Equatable {
    var hasMoreBefore = false
    var hasMoreAfter = false
}

extension SessionSurface {
    /// A chevron on a fade from translucent black at the edge to nothing, so it reads as the row running on and not as a button laid over the labels.
    private func dockEdgeFade<Chevron: View>(_ edge: HorizontalEdge, isShown: Bool, @ViewBuilder chevron: () -> Chevron) -> some View {
        chevron()
            .frame(width: ChromeMetrics.dockChevronRoom + 18, height: ChromeMetrics.dockCollapsedHeight, alignment: edge == .leading ? .leading : .trailing)
            .background {
                LinearGradient(
                    colors: [.black.opacity(0.22), .black.opacity(0.08), .black.opacity(0)],
                    startPoint: edge == .leading ? .leading : .trailing,
                    endPoint: edge == .leading ? .trailing : .leading
                )
                .opacity(isShown ? 1 : 0)
            }
    }
}
