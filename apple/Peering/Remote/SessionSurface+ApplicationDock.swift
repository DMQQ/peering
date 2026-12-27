import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    /// How far the card's tip reaches over the rail's edge towards the held icon, as the portrait card's reaches into the dock.
    private static let railTipOverlap: CGFloat = 4

    /// The same apps as the portrait dock, by the same rule. None while the keyboard is up.
    var applicationDockItems: [DockApp] {
        model.showKeyboard ? [] : dockRailApps
    }

    /// The dock's apps, one icon each, in the column under the avatar. Replaces the dock along the bottom edge, which sat where the picture and the home indicator are.
    /// Erased, like the card below: the chrome's generic type sits near the stack limit the runtime demangler has, and a deeper one crashes the first draw of a session.
    func applicationTray(_ apps: [DockApp], maxHeight: CGFloat) -> AnyView {
        AnyView(ControlRail(maxHeight: maxHeight) {
            ForEach(apps) { app in
                dockAppButton(app, axis: .vertical)
                    .accessibilityHint("Shows this application on the Mac")
            }
        }
        // The card's tip points at where the icon was when it was held.
        .scrollDisabled(dockWindowsApp != nil)
        .background { railWindowsDim }
        .onDisappear { dockWindowsApp = nil })
    }

    /// Behind the rail, so another icon can still be held, and over everything else, so a tap there only closes the card.
    private var railWindowsDim: some View {
        Color.black
            .opacity(dockWindowsApp == nil ? 0 : 0.5)
            // Oversized, since it is only as placed as the rail it hangs from.
            .frame(width: 3000, height: 3000)
            .contentShape(Rectangle())
            .allowsHitTesting(dockWindowsApp != nil)
            .onTapGesture { dockWindowsApp = nil }
            // A drag as well, as beside the avatar's card: one let through would start the stick, which sends the rail away from under its card.
            .gesture(DragGesture(minimumDistance: 4).onChanged { _ in dockWindowsApp = nil })
            .accessibilityHidden(true)
            .animation(Motion.tap, value: dockWindowsApp == nil)
    }

    /// Beside the rail, level with the app whose icon was held, for a layer that fills the chrome.
    func railWindowsCard(_ apps: [DockApp], in chrome: GeometryProxy) -> AnyView {
        let callout = RailCallout(
            anchor: dockWindowsAnchorX - chrome.frame(in: .global).minY,
            height: chrome.size.height,
            margin: ChromeMetrics.edgeInset
        )
        return AnyView(ZStack(alignment: .topLeading) {
            // Fills the layer, so the card's guide below is measured from the chrome's top.
            Color.clear.allowsHitTesting(false)
            if dockWindowsApp != nil, let app = apps.first(where: { $0.id == dockWindowsApp }) {
                DockAppWindowsPanel(app: app, tipOffset: nil, rail: callout) { dockWindowsApp = nil }
                    // No identity per app: one card slides to the next icon and changes what it holds.
                    .transition(reducesMotion ? .opacity : RailCardScale.transition(callout))
                    .alignmentGuide(.top) { -callout.top(cardHeight: $0.height) }
            }
        }
        .padding(.leading, ChromeMetrics.edgeInset + RailMetrics.roomy.width - Self.railTipOverlap)
        .animation(.snappy(duration: 0.22, extraBounce: 0), value: dockWindowsApp)
        .onChange(of: openPanel) { dockWindowsApp = nil }
        .onDisappear { dockWindowsApp = nil })
    }
}

/// The rail card's scale on its way in and out, about its tip. The tip's place on the card depends on the card's height, which only the laid-out card knows.
private struct RailCardScale: ViewModifier {
    let scale: CGFloat
    let callout: RailCallout

    static func transition(_ callout: RailCallout) -> AnyTransition {
        .modifier(active: RailCardScale(scale: 0.92, callout: callout), identity: RailCardScale(scale: 1, callout: callout))
            .combined(with: .opacity)
    }

    func body(content: Content) -> some View {
        content.visualEffect { [scale, callout] card, proxy in
            let height = max(proxy.size.height, 1)
            return card.scaleEffect(scale, anchor: UnitPoint(x: 0, y: 0.5 + callout.tipOffset(cardHeight: height) / height))
        }
    }
}
