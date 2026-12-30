import PeeringKit
import RemoteCore
import SwiftUI

/// The remote with no picture: a pad for the pointer, the clicks, a few keys, and the Mac's own Spaces and lock.
struct RemoteDockView: View {
    @Environment(SessionModel.self) private var model
    /// Held by reference: a struct in @State rebuilt the whole dock on every move of a drag.
    @State private var engineBox = RemoteDockEngineBox()
    @State private var touch = RemoteDockTouch()
    @State private var ripple: RemoteDockRipple?
    @State private var openPanel: RemoteDockPanel?
    @State private var arrowPad = ArrowPad()
    @State private var padFillsScreen = false
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private static let padInset = ChromeMetrics.edgeInset
    /// Up from this view's own bottom, which stops at the safe area, so the dock stands `bottomInset` off the screen's edge.
    private static var dockLift: CGFloat { ChromeMetrics.bottomInset - DeviceScene.bottomInset - padInset }

    private var isShort: Bool { verticalSizeClass == .compact }

    var body: some View {
        Group {
            if isShort { sideLayout } else { stackedLayout }
        }
        .padding(.horizontal, ChromeMetrics.edgeInset)
        .padding(.top, 8)
        .padding(.bottom, Self.padInset)
        // The typing bar floats over the pad: reaching the screen's edge keeps its inset from shrinking the pad.
        .ignoresSafeArea(.container, edges: model.showKeyboard ? .bottom : [])
        .background(ColorPalette.backdrop.ignoresSafeArea())
        .modifier(HostPointerWatch(model: model) { reported in
            guard HostPointerAdoption.adopts(isTouched: !touch.points.isEmpty, hasPlacedPointer: touch.hasPlacedPointer) else { return }
            engineBox.engine.adopt(x: reported.point.x, y: reported.point.y)
        })
        .onDisappear {
            run(engineBox.engine.endDrag())
            model.showKeyboard = false
        }
    }

    /// Landscape phones: the pad takes the width and the controls sit beside it, with a panel drawn over the pad.
    private var sideLayout: some View {
        HStack(spacing: 8) {
            ZStack {
                pad
                if let panel = panelContent, !padFillsScreen {
                    panel
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background { Color.clear.glassSurface(in: RoundedRectangle(cornerRadius: 24, style: .continuous)) }
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .transition(.blurReplace)
                }
            }
            if !padFillsScreen, !model.showKeyboard {
                RemoteDockSideRail(items: items, openPanel: openPanel)
                    .arrowPad(arrowPad, side: .beside, press: press)
            }
        }
    }

    private var stackedLayout: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 12) {
                pad
                if !padFillsScreen {
                    // Only the shut dock's room: opening it or a panel draws over the pad rather than shrinking it.
                    Color.clear.frame(height: max(0, RemoteDockControls.restingHeight + Self.dockLift))
                }
            }
            if !padFillsScreen, !model.showKeyboard {
                RemoteDockControls(
                    items: items,
                    openPanel: openPanel,
                    panel: panelContent,
                    onClosePanel: closePanel
                )
                .arrowPad(arrowPad, side: .above(lift: 0), press: press)
                .padding(.bottom, Self.dockLift)
            }
        }
    }

    private var hostID: String? { model.activeSession?.hostID }

    private var pad: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return ZStack {
            ColorPalette.surface
            RemoteDockTouchField(touch: touch, ripple: ripple)
            RemoteDockPad(actions: padActions)
                .onGeometryChange(for: CGSize.self, of: \.size) { engineBox.padSize = $0 }
        }
        .clipShape(shape)
        // A tap away from a sheet puts it away rather than clicking on the Mac.
        .overlay {
            if openPanel != nil {
                Color.clear.contentShape(Rectangle()).onTapGesture(perform: closePanel)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button {
                withAnimation(Motion.settle) { padFillsScreen.toggle() }
            } label: {
                Image(systemName: padFillsScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ColorPalette.ink)
                    .frame(width: 36, height: 36)
                    .glassSurface(in: Circle(), interactive: true)
                    .fingerTarget()
            }
            .buttonStyle(RailButtonStyle(scale: 0.9, haptic: true))
            .padding(8)
            .accessibilityLabel(padFillsScreen ? String(localized: "Exit full screen") : String(localized: "Full screen"))
        }
        .frame(maxHeight: .infinity)
    }

    private func toggle(_ panel: RemoteDockPanel) {
        withAnimation(Motion.settle) {
            openPanel = openPanel == panel ? nil : panel
            if openPanel != nil {
                model.showKeyboard = false
                arrowPad.isOpen = false
            }
        }
    }

    private func toggleArrows() {
        arrowPad.isOpen.toggle()
        if openPanel != nil { closePanel() }
    }

    private func press(_ arrow: ArrowKey) {
        model.press(keyCode: arrow.macKeyCode)
    }

    private func closePanel() {
        withAnimation(Motion.settle) { openPanel = nil }
    }

    private var panelContent: AnyView? {
        switch openPanel {
        case .apps:
            hostID.map { AnyView(RemoteDockAppsPanel(hostID: $0, onClose: closePanel)) }
        case .shortcuts:
            AnyView(RemoteDockShortcutsPanel())
        case .desktops:
            AnyView(RemoteDockDesktopsPanel(onClose: closePanel))
        case .keys, .ports, nil:
            nil
        }
    }

    private var items: [RemoteDockItem] {
        RemoteDockItem.all(desktops: desktops, arrows: arrowPad, actions: controlActions)
    }

    private var desktops: (count: Int, current: Int?)? {
        guard let display = model.catalog?.spaceInfo?.displays.first else { return nil }
        return (display.count, display.current)
    }

    private var controlActions: RemoteDockControlActions {
        RemoteDockControlActions(
            onKeyboard: { withAnimation(Motion.settle) { openPanel = nil; model.showKeyboard.toggle() } },
            onDesktops: { toggle(.desktops) },
            onApps: { toggle(.apps) },
            onShortcuts: { toggle(.shortcuts) },
            onArrows: toggleArrows,
            onKey: press
        )
    }

    private func swiped(_ swipe: TrackpadSwipe) {
        for command in swipe.commands(spaces: model.catalog?.spaceInfo) { model.send(command) }
    }

    private func press(_ key: RemoteDockKey) {
        model.press(keyCode: key.keyCode)
    }

    private var padActions: RemoteDockPadActions {
        RemoteDockPadActions(
            onMove: movePointer(byPadFraction:),
            onTap: { run(engineBox.engine.tap()) },
            onTwoFingerTap: { run(engineBox.engine.twoFingerTap()) },
            onScroll: { run(engineBox.engine.scroll(dx: $0.width, dy: $0.height)) },
            onDragBegin: { run(engineBox.engine.beginDrag()) },
            onDragEnd: { run(engineBox.engine.endDrag()) },
            onTouch: { touch.points = $0 },
            onPress: { ripple = RemoteDockRipple(point: $0, start: .now) },
            onSwipe: swiped
        )
    }

    private func movePointer(byPadFraction fraction: CGSize) {
        let padSize = engineBox.padSize
        // Before the first picture there is no screen to measure against, and the fraction moves as it is.
        let screen = model.capturePointSize.width > 0 ? model.capturePointSize : padSize
        let travel = TrackpadEngine.travel(padFraction: fraction, padSize: padSize, screen: screen)
        let speed = CGFloat(model.pointerSpeed)
        run(engineBox.engine.move(dx: travel.width * speed, dy: travel.height * speed, padWidth: screen.width, padHeight: screen.height))
    }

    private func run(_ events: [TrackpadEngine.Event]) {
        for event in events {
            switch event {
            case .move(let x, let y):
                touch.hasPlacedPointer = true
                model.send(.mouseMove(to: NormalizedPoint(x: x, y: y)))
            case .press(let right):
                ClickHaptic.play()
                model.send(.mouseDown(button: right ? .right : .left))
            case .release(let right): model.send(.mouseUp(button: right ? .right : .left))
            case .scroll(let dx, let dy): model.send(.scroll(dx: dx, dy: dy))
            }
        }
    }
}

#if DEBUG
#Preview("Relay, shut dock") {
    RemoteDockView()
        .previewEnvironment(.connected(.relay))
}

#Preview("Landscape, side rail") {
    RemoteDockView()
        .previewEnvironment(.connected(.relay))
        .previewInterfaceOrientation(.landscapeLeft)
}
#endif
