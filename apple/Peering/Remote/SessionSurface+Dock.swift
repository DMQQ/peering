import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return isEmpty ? [] : [self] }
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0 ..< Swift.min($0 + size, count)])
        }
    }
}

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
                    Rectangle().fill(.white.opacity(0.12)).frame(width: width, height: 1)
                }
                // The dock's own frame, not the tray's: the tray changes size every frame of a drag, and reporting that wrote to the screen's state each time.
                dockCard(width: width)
                    .reportChromeFrame(.dock, into: $chromeFrames)
                    .zIndex(1)
            }
            .clipShape(shape)
            .background { TrayGlass(drag: panelDragState, topRadius: topRadius, bottomRadius: dockCornerRadius) }

        }
        .frame(width: width)
        .overlay { dockPageArrows(dockSheets) })
    }

    var dockCornerRadius: CGFloat { ChromeMetrics.dockCollapsedRadius }

    private func dockCard(width: CGFloat) -> some View {
        let sheets = dockSheets
        // The next page's first button shows at the edge so the row reads as scrollable; a lone page fills the width.
        let peek = sheets.count > 1 ? ChromeMetrics.dockPeek : 0
        return ScrollView(.horizontal, showsIndicators: false) {
            // Lazy: only the sheet on screen is built, where every sheet's buttons used to be made at connect, under the connecting fade.
            LazyHStack(spacing: 0) {
                ForEach(sheets) { sheet in
                    dockSheetView(sheet)
                        .overlay(alignment: .leading) { dockGroupDivider(isShown: sheet.startsGroup) }
                        .containerRelativeFrame(.horizontal) { length, _ in length - peek }
                        .id(sheet.id)
                }
            }
            .scrollTargetLayout()
            .padding(.trailing, peek)
            .offset(x: dockNudge)
        }
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        .scrollPosition(id: $dockPage)
        .dockPagingHint(
            DockPagingHint(pageIDs: sheets.map(\.id), current: dockPage),
            pageCount: sheets.count,
            isOnFirstPage: dockPage == nil || dockPage == sheets.first?.id,
            nudge: $dockNudge
        )
        .frame(height: ChromeMetrics.buttonHeight)
        .padding(.vertical, ChromeMetrics.railPadding)
        // Room for the page chevrons drawn over each end, so they sit beside the buttons and not on them.
        .padding(.horizontal, sheets.count > 1 ? ChromeMetrics.dockChevronRoom : ChromeMetrics.railSidePadding)
        // The height as well as the width, and it is the bar's own number rather than a copy
        // of it: ``dockHeight`` is what the pointer above is placed from, and until this was
        // pinned it was also a number the bar could disagree with. A content-sized bar is
        // only as tall as its contents, and the moment any cell in it is flexible in height
        // the column hands the bar whatever it has going spare, which it did, over the
        // picture, for the whole of the key row's room. Fixed, the two readings of "how
        // tall is the dock" cannot drift.
        .frame(width: width, height: dockCardHeight)
    }

    /// A hairline where one group of controls ends and the next begins, as the one after the apps already has.
    private func dockGroupDivider(isShown: Bool) -> some View {
        Capsule()
            .fill(Color.white.opacity(isShown ? 0.16 : 0))
            .frame(width: 1, height: ChromeMetrics.dockDividerHeight)
            .allowsHitTesting(false)
    }

    func dockRow<Item: Identifiable, Content: View>(
        _ items: [Item],
        columns: Int? = nil,
        @ViewBuilder item: @escaping (Item) -> Content
    ) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<(columns ?? dockColumnCount), id: \.self) { index in
                if index < items.count {
                    item(items[index])
                } else {
                    emptyDockSlot
                }
            }
        }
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

    var dockSheets: [DockSheet] {
        let capacity = dockColumnCount
        let appPages = dockAppSheets(columns: capacity)
        // The apps page already has Apps and Keyboard, so the controls do not offer them a second time.
        let repeated: Set<DockControl> = appPages.isEmpty ? [] : [.sources, .keys]
        let hidden = streamsOneWindowOrApp ? DockControl.needsWholeScreen : []
        let controls = DockPaging.pages(of: DockControl.portraitGroups, capacity: capacity, excluding: hidden.union(repeated))
            .enumerated().map { index, page in
                DockSheet(id: "controls-\(index)", controls: page.items, edits: [], startsGroup: page.startsGroup)
            }
        // The app on screen gets the second place: the first sheet never moves, and what the app
        // offers is one swipe away rather than behind every other control.
        guard let profile = activeApplicationProfile, let first = controls.first else {
            return appPages + controls
        }
        let actions = profile.actions.map { action in
            QuickAction(chord: action.title, label: action.label, accessibilityLabel: action.detail) {
                sendKey(keyCode: action.keyCode, modifiers: action.modifiers)
            }
        }
        let app = actions.chunked(into: capacity).enumerated().map { index, chunk in
            DockSheet(
                id: "app-\(profile.id)-\(index)",
                controls: [],
                edits: chunk,
                applicationName: profile.name
            )
        }
        return appPages + [first] + app + controls.dropFirst()
    }

    @ViewBuilder
    func dockSheetView(_ sheet: DockSheet) -> some View {
        if !sheet.apps.isEmpty {
            dockRow(dockAppCells(sheet.apps), columns: max(dockColumnCount, Self.dockAppsColumns)) { dockAppCellView($0) }
        } else if sheet.edits.isEmpty {
            // As many cells as there are controls: a page padded to the dock's column count showed holes on the last page of a group.
            dockRow(sheet.controls, columns: sheet.controls.count) { dockControlView($0) }
        } else {
            dockRow(sheet.edits, columns: sheet.edits.count) { edit in
                ShortcutRailButton(
                    chord: edit.chord,
                    label: edit.label,
                    accessibilityLabel: edit.accessibilityLabel,
                    action: edit.action
                )
            }
        }
    }

    @ViewBuilder
    func dockControlView(_ control: DockControl) -> some View {
        switch control {
        case .mode: modeButton
        case .sources: sourcesButton
        case .keys: keysButton
        case .shortcuts: shortcutsButton
        case .trackpad: trackpadButton
        case .clipboard: clipboardButton
        case .files: filesButton
        case .escape: escapeButton
        case .tab: tabButton
        case .spotlight: spotlightButton
        case .missionControl: missionControlButton
        case .up: RailButton(icon: "chevron.up", label: "Up") { sendKey(keyCode: 126) }
        case .down: RailButton(icon: "chevron.down", label: String(localized: "Down")) { sendKey(keyCode: 125) }
        case .left: RailButton(icon: "chevron.left", label: String(localized: "Left")) { sendKey(keyCode: 123) }
        case .right: RailButton(icon: "chevron.right", label: String(localized: "Right")) { sendKey(keyCode: 124) }
        case .delete: RailButton(icon: "delete.backward", label: "Delete") { model.handleBackspace() }
        }
    }

}

extension SessionSurface {
    /// An arrow at the edge the dock still has pages past, drawn over the tray so it keeps its height and no label is covered.
    @ViewBuilder
    func dockPageArrows(_ sheets: [DockSheet]) -> some View {
        if sheets.count > 1 {
            let current = sheets.firstIndex { $0.id == dockPage } ?? 0
            HStack {
                dockEdgeFade(.leading, isShown: current > 0) { ScrollChevron(symbol: "chevron.compact.left", isShown: current > 0) }
                Spacer(minLength: 0)
                dockEdgeFade(.trailing, isShown: current < sheets.count - 1) { ScrollChevron(symbol: "chevron.compact.right", isShown: current < sheets.count - 1) }
            }
            .clipShape(RoundedRectangle(cornerRadius: dockCornerRadius, style: .continuous))
            .frame(height: ChromeMetrics.dockCollapsedHeight)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .animation(Motion.tap, value: current)
        }
    }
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
