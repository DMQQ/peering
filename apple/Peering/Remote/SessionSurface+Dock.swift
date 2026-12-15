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
        return AnyView(VStack(spacing: ChromeMetrics.dockDotsGap) {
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
        .overlay(alignment: .bottom) { dockPageDots(dockSheets).offset(y: 12) })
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
        .padding(.horizontal, ChromeMetrics.railSidePadding)
        // The height as well as the width, and it is the bar's own number rather than a copy
        // of it: ``dockHeight`` is what the pointer above is placed from, and until this was
        // pinned it was also a number the bar could disagree with. A content-sized bar is
        // only as tall as its contents, and the moment any cell in it is flexible in height
        // the column hands the bar whatever it has going spare, which it did, over the
        // picture, for the whole of the joystick's room. Fixed, the two readings of "how
        // tall is the dock" cannot drift.
        .frame(width: width, height: dockCardHeight)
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
        return max(ChromeMetrics.dockColumns, min(fit, DockControl.portraitCore.count))
    }

    var dockSheets: [DockSheet] {
        let capacity = dockColumnCount
        let appPages = dockAppSheets(columns: capacity)
        // The apps page already has Apps and Keyboard, so the controls do not offer them a second time.
        let repeated: Set<DockControl> = appPages.isEmpty ? [] : [.sources, .keys]
        let controls = DockControl.portrait(columns: capacity).filter { !repeated.contains($0) }
            .chunked(into: capacity).enumerated().map { index, chunk in
                DockSheet(id: "controls-\(index)", controls: chunk, edits: [])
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
            dockRow(sheet.controls) { dockControlView($0) }
        } else {
            dockRow(sheet.edits) { edit in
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

    /// Both keys are given the same frame whatever size they are drawn at, so the row balances
    /// around the stick and the stick lands on the centre exactly. Framed to their own widths,
    /// the smaller Back would leave the stick seven points off the middle, which is the amount
    /// that reads as the screen being slightly crooked rather than as a mistake.
    var portraitPointer: some View {
        HStack(alignment: .center, spacing: ChromeMetrics.panelGap) {
            Group {
                if pointerControl == .joystick { Color.clear } else { backKey }
            }
            .frame(width: ChromeMetrics.quickKeySize, height: ChromeMetrics.quickKeySize)
            if pointerControl == .joystick { orbitingJoystick(angles: [180, 144, 108, 72, 40]) }
            returnKey
                .frame(width: ChromeMetrics.quickKeySize, height: ChromeMetrics.quickKeySize)
        }
        .padding(.horizontal, ChromeMetrics.edgeInset)
    }
}

extension SessionSurface {
    /// Which page the dock is on, and how many there are: drawn just under the tray, outside its layout, so the tray keeps its height and no label is covered.
    @ViewBuilder
    func dockPageDots(_ sheets: [DockSheet]) -> some View {
        if sheets.count > 1 {
            let current = sheets.firstIndex { $0.id == dockPage } ?? 0
            HStack(spacing: 4) {
                ForEach(sheets.indices, id: \.self) { index in
                    Circle()
                        .fill(.white.opacity(index == current ? 0.8 : 0.28))
                        .frame(width: 4, height: 4)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
