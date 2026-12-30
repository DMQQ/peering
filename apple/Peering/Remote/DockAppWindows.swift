import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

/// A held dock icon opens the app's windows in a floating card.
struct DockAppWindows: ViewModifier {
    let app: DockApp
    /// The app whose card is up. The surface owns it, so holding another icon moves the card straight there.
    @Binding var shownApp: String?
    /// The held icon's middle along its dock, which the card stands over or beside.
    @Binding var anchor: CGFloat
    @Binding var tappedApp: String?
    /// The way the dock runs: across the screen for the row, down it for the landscape rail.
    var axis = Axis.horizontal
    @State private var middle: CGFloat = 0

    func body(content: Content) -> some View {
        content
            // Not a SwiftUI long press then drag: a `DragGesture` on an icon, even beside the button's tap or second in a sequence, takes the scroll view's pan, and neither dock could be scrolled from an icon.
            // The button ignores the lift while this card is up. The same finger can slide on into the card and lift on what it wants.
            .gesture(DockAppHold(
                began: { if shownApp != app.bundleIdentifier { show() } },
                moved: { SlidePick.dockCard.slide(to: $0) },
                lifted: { SlidePick.dockCard.release() },
                cancelled: { SlidePick.dockCard.cancel() }
            ))
            .onChange(of: tappedApp) {
                guard tappedApp == app.bundleIdentifier else { return }
                tappedApp = nil
                show()
            }
            .onGeometryChange(for: CGFloat.self) { [axis] in
                axis == .horizontal ? $0.frame(in: .global).midX : $0.frame(in: .global).midY
            } action: { middle = $0 }
            .sensoryFeedback(.impact(weight: .medium), trigger: shownApp == app.bundleIdentifier) { _, shown in shown }
            .accessibilityAction(named: Text("Windows")) { show() }
    }

    private func show() {
        anchor = middle
        shownApp = app.bundleIdentifier
    }
}

struct DockAppWindowsPanel: View {
    let app: DockApp
    /// The held icon, across from the card's middle. `nil` for a card that points at nothing, or at the rail.
    let tipOffset: CGFloat?
    /// Set beside the landscape rail: the tip is on the leading edge, and the card is no taller than the screen has room for.
    var rail: RailCallout?
    var close: () -> Void

    @Environment(SessionModel.self) private var model
    @State private var overflow = RailOverflow()
    @ScaledMetric(relativeTo: .subheadline) private var symbolWidth: CGFloat = 20

    static let width: CGFloat = 300
    private static let padding: CGFloat = 16
    private static let tile = CGSize(width: 128, height: 80)

    private var windows: [CaptureSourceDescriptor] {
        model.catalog?.windows(ofApplication: app.bundleIdentifier) ?? []
    }

    var body: some View {
        glass(
            ZStack(alignment: .top) {
                fitted
                    .id(app.id)
                    .transition(.opacity.combined(with: .blurReplace))
            }
            .padding(Self.padding)
            .frame(width: Self.width, alignment: .leading)
            .padding(.bottom, tipOffset == nil ? 0 : CalloutShape.tipHeight)
            .padding(.leading, rail == nil ? 0 : CalloutShape.tipHeight)
        )
        .chromeTextSize()
        .accessibilityAction(.escape, close)
        .task(id: app.id) { model.send(.refreshSourceThumbnails) }
    }

    @ViewBuilder
    private func glass(_ card: some View) -> some View {
        if let rail {
            // Where the tip stands depends on how tall the card came out, which only the laid-out card knows.
            card.background {
                GeometryReader { proxy in
                    Color.clear.glassSurface(in: CalloutShape(tipOffset: rail.tipOffset(cardHeight: proxy.size.height), edge: .leading), tint: ColorPalette.glassRaisedTint)
                }
            }
        } else {
            card.glassSurface(in: CalloutShape(tipOffset: tipOffset ?? 0, hasTip: tipOffset != nil), tint: ColorPalette.glassRaisedTint)
        }
    }

    /// Beside the rail the rows scroll inside the glass: a running app's card is taller than a phone held sideways.
    @ViewBuilder private var fitted: some View {
        if let rail {
            ViewThatFits(in: .vertical) {
                content(slides: true)
                ScrollView { content(slides: false) }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    .onScrollGeometryChange(for: RailOverflow.self) { geometry in
                        RailOverflow(
                            above: geometry.visibleRect.minY > 2,
                            below: geometry.visibleRect.maxY < geometry.contentSize.height - 2
                        )
                    } action: { _, new in overflow = new }
                    .railScrollHints(overflow)
            }
            .frame(maxHeight: max(0, rail.room - Self.padding * 2))
        } else {
            content(slides: true)
        }
    }

    private func content(slides: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ApplicationIcon(data: app.icon, fallback: "app", size: 28, showsTile: false)
                    .accessibilityHidden(true)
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
            actions(slides: slides)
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

    @ViewBuilder
    private func actions(slides: Bool) -> some View {
        let entries = model.appActions(bundleIdentifier: app.bundleIdentifier, name: app.title, isRunning: app.isRunning)
        VStack(spacing: 6) {
            ForEach(entries.filter { !$0.isDestructive }) { row($0) }
            if entries.contains(where: \.isDestructive) {
                Divider().overlay(.white.opacity(0.14)).padding(.vertical, 4)
                ForEach(entries.filter(\.isDestructive)) { row($0) }
            }
        }
        // Not while the rows scroll: the drag moves them under the finger, and lifting would pick whichever arrived.
        .simultaneousGesture(SlidePick.dockCard.drag, including: slides ? .all : .subviews)
    }

    private func row(_ entry: AppAction) -> some View {
        Button(role: entry.isDestructive ? .destructive : nil) {
            entry.perform()
            close()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: entry.symbol)
                    .frame(width: symbolWidth)
                Text(entry.title)
                Spacer(minLength: 0)
            }
            .font(.subheadline)
            .foregroundStyle(entry.isDestructive ? ColorPalette.danger : ColorPalette.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 40)
            .fingerTarget()
        }
        .buttonStyle(RowPressStyle())
        // Per app: the card moves from icon to icon, and a row must never act for the one before.
        .slideTarget("\(app.id):\(entry.title)", on: SlidePick.dockCard) {
            entry.perform()
            close()
        }
    }
}
