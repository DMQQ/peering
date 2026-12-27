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
    @Binding var tappedApp: String?
    @State private var midX: CGFloat = 0

    func body(content: Content) -> some View {
        content
            // Beside the button's tap, not above it: at high priority this took every tap and the icons did nothing.
            // The button ignores the lift while this card is up. The same finger can slide on into the card and lift on what it wants.
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.35)
                    .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
                    .onChanged { value in
                        guard case .second(true, let drag) = value else { return }
                        if shownApp != app.bundleIdentifier { show() }
                        if let drag { SlidePick.dockCard.slide(to: drag.location) }
                    }
                    .onEnded { _ in SlidePick.dockCard.release() }
            )
            .onChange(of: tappedApp) {
                guard tappedApp == app.bundleIdentifier else { return }
                tappedApp = nil
                show()
            }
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
    /// The held icon, across from the card's middle. `nil` for a card that points at nothing.
    let tipOffset: CGFloat?
    var close: () -> Void

    @Environment(SessionModel.self) private var model

    static let width: CGFloat = 300
    private static let tile = CGSize(width: 128, height: 80)

    private var windows: [CaptureSourceDescriptor] {
        model.catalog?.windows(ofApplication: app.bundleIdentifier) ?? []
    }

    var body: some View {
        ZStack(alignment: .top) {
            content
                .id(app.id)
                .transition(.opacity.combined(with: .blurReplace))
        }
        .padding(16)
        .frame(width: Self.width, alignment: .leading)
        .padding(.bottom, tipOffset == nil ? 0 : CalloutShape.tipHeight)
        .glassSurface(in: CalloutShape(tipOffset: tipOffset ?? 0, hasTip: tipOffset != nil))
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

            if model.requestedApplicationBundleID == app.bundleIdentifier { desktopRow }
            actions
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tile(_ window: CaptureSourceDescriptor) -> some View {
        Button {
            // As picking a window does everywhere else; "Bring up" below is the one that raises it on the Mac.
            model.selectSource(window.source)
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

    private var desktopRow: some View {
        row(AppAction(title: String(localized: "Back to desktop"), symbol: "desktopcomputer", isDestructive: false) {
            model.showMainDisplay()
        })
    }

    @ViewBuilder private var actions: some View {
        let entries = model.appActions(bundleIdentifier: app.bundleIdentifier, name: app.title, isRunning: app.isRunning)
        VStack(spacing: 6) {
            ForEach(entries.filter { !$0.isDestructive }) { row($0) }
            if entries.contains(where: \.isDestructive) {
                Divider().overlay(.white.opacity(0.14)).padding(.vertical, 4)
                ForEach(entries.filter(\.isDestructive)) { row($0) }
            }
        }
        .simultaneousGesture(SlidePick.dockCard.drag)
    }

    private func row(_ entry: AppAction) -> some View {
        Button(role: entry.isDestructive ? .destructive : nil) {
            entry.perform()
            close()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: entry.symbol)
                    .frame(width: 20)
                Text(entry.title)
                Spacer(minLength: 0)
            }
            .font(.subheadline)
            .foregroundStyle(entry.isDestructive ? ColorPalette.danger : ColorPalette.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        // Per app: the card moves from icon to icon, and a row must never act for the one before.
        .slideTarget("\(app.id):\(entry.title)", on: SlidePick.dockCard) {
            entry.perform()
            close()
        }
    }
}
