import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

/// The stack the session lives in: the mode picker at its root, with the Mac's picture or the Agents hub pushed over it. The picture's own state lives in ``SessionSurface``, so it animates as part of the page that shows it.
struct RemoteScreen: View {
    @Environment(SessionModel.self) var model
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.verticalSizeClass) var verticalSizeClass

    @State var route: [RemoteRoute] = []
    @State var showsModePicker = false
    /// False until the stack's root has been on screen for a turn: a route pushed before that reaches SwiftUI ahead of the `navigationDestination`, which answers with a yellow triangle over black.
    @State var stackIsReady = false
    @State var watching: ChatWatch?
    @Namespace private var chatZoom

    var body: some View {
        NavigationStack(path: pushedRoute) {
            // A stable container: `modeRoot` swaps between the picker and the session at ready, and a destination attached to the swapped view is registered again each time, so a route pushed in that frame found none.
            ZStack { modeRoot }
                .onAppear(perform: markStackReady)
                .toolbar(rootIsPicker ? .visible : .hidden, for: .navigationBar)
                .navigationDestination(for: RemoteRoute.self) { route in
                    switch route {
                    case .screen:
                        surface
                            .analyticsScreen(.session)
                            .toolbar(showsRemoteBar ? .visible : .hidden, for: .navigationBar)
                            .toolbarBackground(ColorPalette.backdrop, for: .navigationBar)
                            .toolbar { remoteToolbar }
                            .navigationBarBackButtonHidden(!showsRemoteBar)
                            .navigationTitle(model.shownHostName ?? String(localized: "this Mac"))
                            .navigationBarTitleDisplayMode(.inline)
                            .interactivePopDisabled()
                    case .hub: TerminalPanel(route: $route)
                    case .step(let step): TerminalPanel(route: $route, step: step)
                    }
                }
        }
        .environment(\.chatZoomNamespace, chatZoom)
        // On the stack's owner and not on a page: a page's handlers run again each time a pop reveals it.
        .onChange(of: model.phase) { _, phase in
            if phase == .ready { resolveSessionMode() }
        }
        .onChange(of: model.activeSessionID) { _, _ in
            endWatchIfMacChanged()
            resolveSessionMode()
        }
        .onChange(of: route) { _, route in
            endWatchIfHubOpened(route)
        }
        // **The Mac's answer moves the screen, never the tap.** A new shell or chat has no id until the Mac says so; the note is cleared so it opens once.
        .onChange(of: model.newTerminalID) { _, id in
            guard let id else { return }
            model.newTerminalID = nil
            openCreated(.terminal(id))
        }
        .onChange(of: model.newAgentSessionID) { _, id in
            guard let id else { return }
            model.newAgentSessionID = nil
            openCreated(.chat(id))
        }
        .onChange(of: InAppBanner.shared.openRequest, initial: true) { _, _ in
            openFromBanner()
        }
        // Over the stack, not as its root: the mode resolves at ready, so a first pairing never pushes the picture page that also
        // draws this, and swapping the root at ready while the picture is pushed left a yellow triangle in place of the page.
        .overlay { pairingCode }
        .overlay { hubSplit }
        .overlay { backToChat }
        .animation(Motion.settle, value: watching)
        .environment(\.watchOnMac, { watchOnMac(from: $0) })
    }

    @ViewBuilder
    private var pairingCode: some View {
        // Whatever is pushed under it: a Mac that forgot this phone asks for the code while the hub is open, and with the prompt kept for an empty stack the Mac showed a code the phone never did, which left both waiting.
        if case .confirming(let code) = model.phase {
            PairingPrompt(code: code, hostName: model.shownHostName ?? String(localized: "this Mac"))
        }
    }

    private var surface: some View {
        SessionSurface(route: $route, openModePicker: { openModePicker() })
            .environment(\.computerFrame, model.computerFrame(ofHost: model.currentHostID))
    }

    private var rootIsPicker: Bool {
        SessionModeFlow.rootIsPicker(modeResolved: model.activeSession?.modeResolved == true, stackIsReady: stackIsReady, asking: showsModePicker)
    }

    @ViewBuilder
    private var modeRoot: some View {
        if rootIsPicker {
            SessionModePicker(
                modes: SessionMode.allCases,
                hostName: model.shownHostName ?? String(localized: "this Mac"),
                onChoose: { chooseMode($0, source: "picker") },
                onCancel: model.activeSession?.modeResolved == true ? { closeModePicker() } : nil
            )
        } else {
            // Not the picture: it is only ever built as a pushed page, so no second display layer exists for the moment before the mode resolves.
            ColorPalette.backdrop.ignoresSafeArea()
        }
    }
}

#if DEBUG
#Preview("Remote screen, connected over LAN") {
    RemoteScreen()
        .previewEnvironment(.connected(.lan))
}
#endif
