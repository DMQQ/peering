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
            .highPriorityGesture(LongPressGesture(minimumDuration: 0.35).onEnded { _ in show() })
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
    var close: () -> Void

    @Environment(SessionModel.self) private var model

    static let width: CGFloat = 300
    private static let tile = CGSize(width: 128, height: 80)

    private var windows: [CaptureSourceDescriptor] {
        (model.catalog?.windows ?? []).filter { $0.bundleIdentifier == app.bundleIdentifier }
    }

    private var canRaise: Bool { model.activeSession?.wire?.serverHello?.raisesApplications == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(app.title)
                .font(.headline)
                .lineLimit(1)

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
        .padding(16)
        .frame(width: Self.width, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityAction(.escape, close)
        .onAppear { model.send(.refreshSourceThumbnails) }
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
        VStack(spacing: 8) {
            ForEach(entries(closing: windowIDs), id: \.title) { entry in row(entry) }
        }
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
            HStack {
                Text(entry.title)
                Spacer()
                Image(systemName: entry.symbol)
            }
            .font(.subheadline)
            .foregroundStyle(entry.isDestructive ? Color.red : ColorPalette.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.98))
    }

    /// Raised on the Mac and seen on its screen: a phone showing one window or app goes back to the whole display first.
    private func bringUp(windowID: UInt32?) {
        let showsDisplay = model.catalog?.displays.contains { $0.id == model.activeSourceID } == true
        if !showsDisplay, let display = model.catalog?.displays.first { model.selectSource(display.source) }
        model.send(.raiseApplication(bundleIdentifier: app.bundleIdentifier, windowID: windowID))
    }
}
