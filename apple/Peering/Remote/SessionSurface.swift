import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

struct SessionSurface: View {
    @Environment(SessionModel.self) var model
    @Binding var route: [RemoteRoute]
    let openModePicker: () -> Void
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.verticalSizeClass) var verticalSizeClass

    @State var streamLooksPaused = false
    @State var linkRecovery = LinkRecoveryIndicator()
    @State var linkRecoveryRecheckAt: ContinuousClock.Instant?
    @State var dictation = VoiceDictation()
    @State var panelDragState = PanelDragState()
    @State var keyStripMode = KeyStrip.Mode.keys

    @State var pictureViewport = PictureViewportStore()
    @State var pictureClock = PictureClock()
    @State var caretFollowedPoint: NormalizedPoint?
    @State var windowSize: CGSize = .zero
    @State var pointerPlace = ClientPointerPlace()
    @State var pointerClicks = 0
    @State var hasPlacedPointer = false
    @State var isHoldDragging = false
    @State var dragStick: DragStick?
    @State var stickClicks = 0
    @State var dockWindowsApp: String?
    /// A tapped dock icon asking for its card, which the icon's own modifier knows where to put.
    @State var dockTappedApp: String?
    /// What the walkthrough is ringing, so a control that is usually hidden shows for its tip.
    @State var tourSpot: TourTarget?
    @State var dockWindowsAnchor: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) var reducesMotion
    @State var stickButtonsHeld: Set<MouseButton> = []
    @State var sessionCover = SessionCover()
    @State var restoreWallpaper: WallpaperStore.Prepared?
    @AppStorage(PreferenceKeys.hidesPanelAfterSelect) var hidesPanelAfterSelect = true
    @AppStorage(PreferenceKeys.showsPingInPill) var showsPingInPill = false
    @AppStorage(PreferenceKeys.showsVideoStatsInPill) var showsVideoStatsInPill = false

    @State var showsLandscapeHint = false
    @State var landscapeHintTask: Task<Void, Never>?
    @AppStorage(PreferenceKeys.hasSeenLandscapeHint) var hasSeenLandscapeHint = false
    @AppStorage(PreferenceKeys.hasSeenTourScreen) var hasSeenTourScreen = false

    @State var rotationRefused = false

    @State var openPanel: Panel?
    /// Where the Apps tray's top last was, to tell its leftover frame from that of whatever replaces it.
    @State var appsTrayTop: CGFloat?
    @State var openedTrackpadOnArrival = false
    @State var isTrackpadDismissed = false
    @State var isDragLocked = false
    @State var showsKeyboardBar = false
    @AppStorage(DockLayout.storageKey) var storedDockLayout = ""
    /// The keyboard bar's top edge in screen points, so the picture can be centred in what is left above it.
    @State var keyboardBarTop: CGFloat = 0
    @State var arrowPad = ArrowPad()
    /// Its own: a foldable shows the rail and the keyboard bar at once.
    @State var keyboardArrowPad = ArrowPad()
    @State var keyboardBarHeight: CGFloat = 0
    @Namespace var floatingSurface
    @State var statusBarExpanded = false
    @State var collapsedBarWidth: CGFloat = 0
    @State var confirmsSleepMac = false
    @State var landscapeStatusHeight: CGFloat = 0
    @State var statusCardContentHeight: CGFloat = 0
    /// How far the system keyboard reaches up from the bottom of the screen, 0 when none is showing (a hardware keyboard shows none).
    @State var keyboardOverlap: CGFloat = 0
    @State var isImmersive = false
    @State var dockEdges = DockScrollEdges()
    @State var statusBarCollapseTask: Task<Void, Never>?
    /// Unlike copy or paste, `⌘Q` can discard unsaved work, so the permanent button asks once first.
    @State var showsMacFilePicker = false
    @State var showsSpotlight = false

    @State var pointerPadSize = CGSize.zero
    @State var isPointerPadDragging = false
    @State var pointerPadTouch = RemoteDockTouch()
    @State var pointerPadRipple: RemoteDockRipple?

    /// The gesture surface is a UIKit view under SwiftUI's drawing, so a touch aimed at a button reaches it anyway and a slide starts a drag on the Mac.
    @State var chromeFrames: [ChromeRegion: CGRect] = [:]

    @State var transition: PictureTransition?

    @State var heldTile: Int?
    @State var targetTile: Int?
    @State var heldPoint: CGPoint?

    enum Panel {
        case shortcuts
        case trackpad
        case clipboard
        case sources
    }

    var deviceIsLandscape: Bool { DeviceScene.isLandscape }

    var body: some View {
        // `Environment` gives no projected value, so a local `@Bindable` is what the keyboard view binds to.
        @Bindable var model = model
        // Read so the screen re-evaluates when a frame reaches the live layer: the arrangement's drawing waits on ``transition`` ending, which only the unobservable renderer knows. See ``SessionModel/frameArrived``.
        let _ = model.frameArrived
        return GeometryReader { proxy in
            let isLandscape = deviceIsLandscape
            ZStack {
                // Pure black, unlike the backdrop: letterbox bars at 0.04 showed a visible edge against the Mac's own black.
                Color.black.ignoresSafeArea()

                pictureLayers.accessibilityHidden(isUnderRemoteDock)
                // Not in the picture's layers: those move when a sheet covers them, and a highlight carried off screen drops its tip.
                tourPictureSpot
                tourStickSpot
                statusBarBacking
                remoteNoticeLayer
                streamPausedLayer
                zoomPillLayer
                sessionChrome(isLandscape: isLandscape, available: proxy.size).accessibilityHidden(isUnderRemoteDock)
                remoteDock

                // `isBeingPutBack`, not `isResumingAfterDrop`: a cold launch has no `hasBeenReady`, so the narrower flag showed this over the pill's own "Reconnecting…". See ``MacSession/isBeingPutBack``.
                if showsConnectingSequence {
                    ConnectingSequence(reached: connectStage, hostName: model.shownHostName, wallpaper: restoreWallpaper, disconnect: endShownSession) { endSequence() }
                        .transition(.opacity)
                } else if model.phase == .ready, model.frameArrived == 0 {
                    // Ready is the handshake, not the picture: the first keyframe follows, and a bare black screen in between reads as broken.
                    PicturePlaceholder(hostName: model.shownHostName)
                        .padding(.bottom, coveredHeight)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }

                reconnectingCard

                if showsLandscapeHint, !isLandscape {
                    LandscapeHint(
                        rotationRefused: rotationRefused,
                        onRotate: rotateToLandscape,
                        onDismiss: dismissLandscapeHint
                    )
                    .transition(.opacity)
                }
            }
            .environment(\.surfaceLeading, proxy.safeAreaInsets.leading)
            .animation(Motion.settle, value: linkRecovery.stage)
            .onChange(of: linkRecoverySignals, initial: true) { updateLinkRecovery() }
            .task(id: linkRecoveryRecheckAt) { await recheckLinkRecoveryWhenDue() }
            // On the stack: the tips are drawn around the pill, dock and key row, so this must be an ancestor of all three.
            .firstRunTours(dueScreenTours, onStep: { tourSpot = $0 }) { $0.markSeen() }
            // The immersive escape disc goes when pressed, so its region is tracked on the stack, which outlives it.
            .chromeFramePresence(.immersiveEscape, into: $chromeFrames, when: isImmersive)
        }
        .coordinateSpace(.named(SurfaceSpace.name))
        // The keyboard must not resize the picture: a shrinking view moves every control being aimed at.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .macUnlockSheet()
        .macFilePicker(isPresented: $showsMacFilePicker)
        .spotlight(isPresented: $showsSpotlight)
        .modifier(CentredWindowPicker())
        #if DEBUG
        .onChange(of: model.frameArrived > 0, initial: true) { _, arrived in if arrived { applySeededViewport() } }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue,
                  let screen = DeviceScene.window?.screen
            else { return }
            // With a hardware keyboard the system still reports a frame, only as tall as the input bar (about 150 points), and that bar stops short of the strip. A software keyboard is about 300.
            let overlap = max(0, screen.bounds.height - end.minY)
            keyboardOverlap = overlap > 220 ? overlap : 0
        }
        // A sheet over the picture covers it as the keyboard does, a turn of the phone or a picture of another shape changes where it may go: all one scene, and the machine decides what it asks of the picture.
        .onChange(of: pictureScene, initial: true) { _, scene in movePicture { $0.update(scene) } }
        .background(alignment: .bottomLeading) { hiddenTypingFieldWithCaretFollower }
        .overlay(alignment: .topLeading) { caretResumeLayer }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsKeyboardBar, !model.connectingCover.holdsKeyboard {
                keyboardInputBar
                    .transition(.asymmetric(insertion: .identity, removal: .move(edge: .bottom).combined(with: .opacity)))
            }
        }
        .onChange(of: connectingTrigger, initial: true) { _, _ in updateConnectingSequence() }
        .modifier(HostPointerWatch(model: model, moved: adoptHostPointer))
        // A zoom and pan belong to one picture. Not `initial: true`: the first picture has no previous zoom to invalidate.
        .onChange(of: model.picture) { previous, current in
            guard let previous, let current else { return }
            reactToPictureChange(from: previous, to: current)
        }
        // A rotation changes the arrangement's identifier while the Mac keeps capturing the old one, so it is re-asked. See ``SessionModel/refreshMosaicForViewport()``.
        // Not the canvas: it also changes when a window is added, and a second ask would rebuild the arrangement already being built.
        .onChange(of: deviceIsLandscape) { _, isLandscape in
            model.refreshMosaicForViewport()
            model.send(.reportDeviceOrientation(isLandscape: isLandscape))
            // The sheets are laid out for the other orientation, and the picture would keep resting on one that is no longer where it was.
            if isLandscape, openPanel != nil { withAnimation(Motion.settle) { openPanel = nil } }
            if !isLandscape { returnToTrackpad() }
        }
        .onChange(of: chromeFrames[.panel]?.minY) { _, top in
            // Cleared by the next sheet's frame: kept, it held the old scene for any later sheet with the same top.
            appsTrayTop = openPanel == .sources ? top : (top == appsTrayTop ? top : nil)
        }
        .onChange(of: openPanel) { _, panel in if panel == .sources { appsTrayTop = chromeFrames[.panel]?.minY } }
        .onChange(of: openPanel) { previous, panel in
            model.activeSession?.logDiagnostic("panel \(previous.map { "\($0)" } ?? "none") to \(panel.map { "\($0)" } ?? "none")")
            if panel == nil {
                returnToTrackpad()
                // Not while the trackpad is coming straight back: the sheet's frame going missing for a moment would read as no cover.
                if openPanel == nil { chromeFrames[.panel] = nil }
            }
            if panel != .trackpad { releaseDragLock() }
            switch panel {
            case .shortcuts: Analytics.panelOpened(.shortcuts)
            case .trackpad: Analytics.panelOpened(.trackpad)
            case .clipboard: Analytics.panelOpened(.clipboard)
            case .sources: Analytics.panelOpened(.sources)
            case nil: break
            }
            if panel == .sources { askForSourcePictures() }
            if previous == .sources, panel != .sources { stopWatchingSourcePictures() }
        }
        // Keyed on the panel, so closing it is what stops the loop.
        // One floating thing at a time: a panel and the keyboard each close the other.
        .onChange(of: openPanel) { _, panel in
            model.isPanelOpen = coversTyping(panel) || showsTerminals
            if panel != nil {
                model.showKeyboard = false
                withAnimation(Motion.settle) { showsKeyboardBar = false }
            }
        }
        .onChange(of: showsTerminals) { _, shown in
            model.activeSession?.logDiagnostic("terminals hub \(shown ? "opened" : "closed")")
            model.isPanelOpen = shown || coversTyping(openPanel)
            if shown { Analytics.panelOpened(.terminals) }
            if shown { model.showKeyboard = false }
        }
        .onDisappear {
            // Covered by the hub is not gone: the hub counts as an open panel until it is popped.
            model.isPanelOpen = showsTerminals
            endHoldDrag()
            releaseDragLock()
            pictureClock.stop()
            if openPanel == .sources { stopWatchingSourcePictures() }
        }
        .onChange(of: model.showKeyboard, initial: true) { was, shown in
            if shown != was { model.activeSession?.logDiagnostic("keyboard \(shown ? "opened" : "closed")") }
            if !shown, was { returnToTrackpad() }
            if shown {
                // No animation of its own: the bar sits on the keyboard's safe area, so the keyboard's movement carries it. A spring beside it lagged the keyboard.
                showsKeyboardBar = true
                withAnimation(Motion.settle) { openPanel = nil }
            } else {
                withAnimation(Motion.settle) { showsKeyboardBar = false }
            }
        }
        .task(id: openPanel) {
            guard openPanel == .sources, !isImmersive else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.desktopRefreshInterval)
                guard !Task.isCancelled else { return }
                askForFreshDesktops()
            }
        }
        // Again on reconnect with the grid open: the Mac's window pictures do not survive a relaunch there, and the panel never reopened to ask.
        .onChange(of: model.phase, initial: true) { _, phase in
            if phase == .ready { askForSourcePictures() }
            openTrackpadOnFirstPortraitArrival(phase)
        }
        .modifier(DestructiveConfirmation())
        .onChange(of: model.frameArrived) { _, _ in endTransitionIfReady() }
        .onChange(of: model.phase, initial: true) { _, phase in
            guard phase == .ready else {
                abandonPictureTransit()
                return
            }
            presentLandscapeHint()
        }
    }

    // MARK: - Keyboard input bar
}
