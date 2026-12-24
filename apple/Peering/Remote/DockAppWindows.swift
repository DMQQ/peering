import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

/// A held dock icon opens the app's windows in a floating card.
struct DockAppWindows: ViewModifier {
    let app: DockApp
    /// The app whose card is up. The surface owns it, so holding another icon moves the card straight there.
    @Binding var shownApp: String?
    /// The held icon's middle across the screen, which the card stands over.
    @Binding var anchorX: CGFloat
    @State private var midX: CGFloat = 0

    func body(content: Content) -> some View {
        content
            // High priority, or the button under it fires as well when the finger lifts.
            // The same finger can slide on into the card and lift on what it wants.
            .highPriorityGesture(
                LongPressGesture(minimumDuration: 0.35)
                    .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
                    .onChanged { value in
                        guard case .second(true, let drag) = value else { return }
                        if shownApp != app.bundleIdentifier { show() }
                        if let drag { SlidePick.dockCard.slide(to: drag.location) }
                    }
                    .onEnded { _ in SlidePick.dockCard.release() }
            )
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { midX = $0 }
            .sensoryFeedback(.impact(weight: .medium), trigger: shownApp == app.bundleIdentifier) { _, shown in shown }
            .accessibilityAction(named: Text("Windows")) { show() }
    }

    private func show() {
        anchorX = midX
        shownApp = app.bundleIdentifier
    }
}

struct DockAppWindowsPanel: View {
    let app: DockApp
    /// The held icon, across from the card's middle.
    let tipOffset: CGFloat
    var close: () -> Void

    @Environment(SessionModel.self) private var model

    static let width: CGFloat = 300
    private static let tile = CGSize(width: 128, height: 80)

    private var windows: [CaptureSourceDescriptor] {
        (model.catalog?.windows ?? []).filter { $0.bundleIdentifier == app.bundleIdentifier }
    }

    private var canRaise: Bool { model.activeSession?.wire?.serverHello?.raisesApplications == true }

    var body: some View {
        ZStack(alignment: .top) {
            content
                .id(app.id)
                .transition(.opacity.combined(with: .blurReplace))
        }
        .padding(16)
        .frame(width: Self.width, alignment: .leading)
        .padding(.bottom, CalloutShape.tipHeight)
        .glassSurface(in: CalloutShape(tipOffset: tipOffset))
        .accessibilityAction(.escape, close)
        .task(id: app.id) { model.send(.refreshSourceThumbnails) }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ApplicationIcon(data: app.icon, fallback: "app", size: 28, showsTile: false)
                Text(app.title)
                    .font(.headline)
                    .lineLimit(1)
            }

            if windows.isEmpty {
                Text("No open windows")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(windows) { window in tile(window) }
                    }
                }
                .scrollIndicators(.hidden)
            }

            actions
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tile(_ window: CaptureSourceDescriptor) -> some View {
        Button {
            if canRaise, case .window(let id) = window.source {
                bringUp(windowID: id)
            } else {
                model.selectSource(window.source)
            }
            close()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                preview(window)
                    .frame(width: Self.tile.width, height: Self.tile.height)
                    .background(.white.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(window.title)
                    .font(.caption)
                    .lineLimit(1)
                    .frame(width: Self.tile.width, alignment: .leading)
            }
        }
        .buttonStyle(RailButtonStyle(scale: 0.96, haptic: true))
        .accessibilityLabel(window.title)
    }

    @ViewBuilder
    private func preview(_ window: CaptureSourceDescriptor) -> some View {
        if let data = window.thumbnail?.jpegData, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            ApplicationIcon(data: app.icon, fallback: "app", size: 36, showsTile: false)
        }
    }

    @ViewBuilder private var actions: some View {
        let windowIDs = windows.compactMap { window -> UInt32? in
            guard case .window(let id) = window.source else { return nil }
            return id
        }
        let entries = entries(closing: windowIDs)
        VStack(spacing: 6) {
            ForEach(entries.filter { !$0.isDestructive }, id: \.title) { row($0) }
            if entries.contains(where: \.isDestructive) {
                Divider().overlay(.white.opacity(0.14)).padding(.vertical, 4)
                ForEach(entries.filter(\.isDestructive), id: \.title) { row($0) }
            }
        }
        .simultaneousGesture(SlidePick.dockCard.drag)
    }

    private func entries(closing windowIDs: [UInt32]) -> [Entry] {
        var entries: [Entry] = []
        if canRaise, app.isRunning {
            entries.append(Entry(title: String(localized: "Bring up"), symbol: "arrow.up.forward.square") { bringUp(windowID: nil) })
        }
        entries.append(Entry(title: String(localized: "Open"), symbol: "arrow.up.forward.app") { model.openApplication(app.bundleIdentifier) })
        entries.append(Entry(title: String(localized: "New window"), symbol: "plus.rectangle.on.rectangle") {
            model.send(.openNewWindow(bundleIdentifier: app.bundleIdentifier))
        })
        if !windowIDs.isEmpty {
            entries.append(Entry(title: String(localized: "Close"), symbol: "xmark.rectangle", isDestructive: true) {
                for id in windowIDs { model.closeWindow(id) }
            })
        }
        if app.isRunning, model.activeSession?.wire?.serverHello?.quitsApplications == true {
            entries.append(Entry(title: String(localized: "Kill App"), symbol: "xmark.octagon", isDestructive: true) {
                model.send(.quitApplication(bundleIdentifier: app.bundleIdentifier))
            })
        }
        return entries
    }

    private struct Entry {
        let title: String
        let symbol: String
        var isDestructive = false
        let action: () -> Void

        init(title: String, symbol: String, isDestructive: Bool = false, action: @escaping () -> Void) {
            self.title = title
            self.symbol = symbol
            self.isDestructive = isDestructive
            self.action = action
        }
    }

    private func row(_ entry: Entry) -> some View {
        Button(role: entry.isDestructive ? .destructive : nil) {
            entry.action()
            close()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: entry.symbol)
                    .frame(width: 20)
                Text(entry.title)
                Spacer(minLength: 0)
            }
            .font(.subheadline)
            .foregroundStyle(entry.isDestructive ? Color.red : ColorPalette.ink)
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        // Per app: the card moves from icon to icon, and a row must never act for the one before.
        .slideTarget("\(app.id):\(entry.title)", on: SlidePick.dockCard) {
            entry.action()
            close()
        }
    }

    /// Raised on the Mac and seen on its screen: a phone showing one window or app goes back to the whole display first.
    private func bringUp(windowID: UInt32?) {
        let showsDisplay = model.catalog?.displays.contains { $0.id == model.activeSourceID } == true
        if !showsDisplay, let display = model.catalog?.displays.first { model.selectSource(display.source) }
        model.send(.raiseApplication(bundleIdentifier: app.bundleIdentifier, windowID: windowID))
    }
}
