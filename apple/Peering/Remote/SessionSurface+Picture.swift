import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

/// Members are `internal` because `private` is file-scoped and state and gestures live in both files.
extension SessionSurface {
    /// Past the first ask for a missing description, so a slow first picture shows the connecting steps rather than "Stream paused".
    static let pausedCardDelay: Duration = .seconds(4)

    // MARK: - Picture

    private var returningMosaic: CGImage? {
        guard transition?.carry?.carriesOutOfArrangement == false else { return nil }
        return model.renderer.mosaicSnapshot
    }

    var video: some View {
        // No `scaleEffect` or `offset`: placement is a layer transform inside the view, so a pan cannot trail the finger.
        VideoLayerView(
            renderer: model.renderer,
            pictureSize: model.capturePixelSize ?? .zero,
            zoom: effectiveZoom,
            pan: pan,
            sideInsets: UIEdgeInsets(top: 0, left: pictureSideInsets?.leading ?? 0, bottom: 0, right: pictureSideInsets?.trailing ?? 0),
            onLayout: logPictureLayout,
            // While a transition is in flight the frozen layer has its own animated placement; at rest the two are equal, so the cross-fade lands without a jump.
            stillZoom: transition?.zoom ?? effectiveZoom,
            stillPan: transition?.pan ?? pan,
            showsStill: transition != nil,
            stillPicture: model.renderer.stillPicture,
            backdropPicture: returningMosaic,
            backdropZoom: returningMosaic.map {
                pictureScale.base(pixelSize: CGSize(width: $0.width, height: $0.height), in: canvasSize)
            } ?? 1
        )
            .ignoresSafeArea()
            .background { ViewResetWatcher(requests: model.viewResetRequests, onRequest: resetViewForSwitch) }
            // The bar's insertion animates the safe area this view ignores, and the hosted layer
            // glided with it, so the picture moved a little each time the keyboard came or went.
            .transaction { $0.disablesAnimations = true }
            // Not at once: every reconnect is ready a moment before its first picture, and the card would flash over each one.
            // Keyed on the connection too: a redial can arrive ready without the phase ever leaving it, and the card raised for the old stream then stayed up over the new one ("0 frames, waiting for a keyframe") until its first picture.
            .task(id: PausedCardKey(isWaitingForPicture: model.phase == .ready && !model.isVideoStreaming, connection: model.activeSession.map(ObjectIdentifier.init))) {
                streamLooksPaused = false
                guard model.phase == .ready, !model.isVideoStreaming else { return }
                #if DEBUG
                // The pretend Mac never sends a picture, and the card would take every tap a UI test makes.
                if AgentSeed.wantsFakeMac { return }
                #endif
                try? await Task.sleep(for: Self.pausedCardDelay)
                guard !Task.isCancelled else { return }
                streamLooksPaused = true
            }
    }

    /// The last decoded frame stays on screen when the capture stream has stopped (source closed, app quit), and a touch then lands on whatever the Mac shows at that position rather than on what the phone is displaying.
    /// Above the gesture surface: drawn on the picture, the card's Retry and Disconnect were covered by it and every tap panned or clicked the Mac instead.
    /// One notice slot: a reconnect explains the missing picture itself, and two cards stacked over each other.
    @ViewBuilder var streamPausedLayer: some View {
        if streamLooksPaused, !showsReconnectingCard {
            SessionNoticeCard(
                mark: .paused,
                title: String(localized: "Stream paused"),
                detail: model.videoStatus,
                retry: { model.activeSession?.retryNow() },
                disconnect: endShownSession
            )
        }
    }

    /// Above the gesture surface, or the surface takes the tap meant for Unlock.
    @ViewBuilder var remoteNoticeLayer: some View {
        // A sleeping screen is streaming on time and entirely black, so the paused card never fires for it.
        if let notice = model.remoteNotice, let message = HostNoticeText.message(for: notice), model.phase == .ready,
           !isUnlocking(notice) {
            ZStack {
                Color.black.opacity(0.72).ignoresSafeArea()
                    .allowsHitTesting(false)
                VStack(spacing: 12) {
                    Group {
                        Image(systemName: notice.symbol ?? "display.slash")
                            .font(.system(size: 44))
                            .foregroundStyle(.white.opacity(0.9))
                        Text(model.hostPlatform.adapt(HostWireText.localized(message)))
                            .font(.headline)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                        if let displayID = notice.lockedDisplayID {
                            Text(isViewing(displayID)
                                 ? "Tap Unlock to type the password."
                                 : "Its lock screen is on the display, not in what you are viewing.")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.7))
                                .multilineTextAlignment(.center)
                        }
                    }
                    // Hits pass through: an injected event is the activity a sleeping display waits for.
                    .allowsHitTesting(false)

                    if let displayID = notice.lockedDisplayID {
                        NoticeActionButton(title: "Unlock", systemImage: "lock.open.fill") {
                            // The sheet first: the keyboard checks for it, and the lock screen's focused password field opened it a moment before.
                            if let hostID = model.currentHostID { MacUnlockCoordinator.shared.show(hostID: hostID) }
                            withAnimation(Motion.settle) { model.showLockScreen(on: displayID) }
                        }
                    } else if let displayID = notice.promptDisplayID {
                        NoticeActionButton(title: "Enter password", systemImage: "key.fill") {
                            if let hostID = model.currentHostID { MacUnlockCoordinator.shared.showAuthorization(hostID: hostID) }
                        }
                        NoticeActionButton(title: "Show whole screen", systemImage: "display") {
                            withAnimation(Motion.settle) { model.selectSource(.display(displayID)) }
                        }
                    }
                }
                .padding(32)
            }
        }
    }

    private func isViewing(_ displayID: UInt32) -> Bool {
        model.activeSourceID == CaptureSource.display(displayID).stableID
    }

    private func isUnlocking(_ notice: NoticePayload) -> Bool {
        // One lock prompt at a time: with the sheet up, the overlay behind it said the same thing.
        if MacUnlockCoordinator.shared.presentedHostID != nil { return true }
        guard let displayID = notice.lockedDisplayID else { return false }
        return model.showKeyboard && isViewing(displayID)
    }

    var clientCursor: some View {
        Group {
            if interactionMode.tapsReachTheMac,
               model.phase == .ready,
               // A mosaic takes no input, so a pointer drawn where the last tap landed would be false. The Mac draws the real pointer into each tile.
               !model.isShowingMosaic,
               let point = CanvasGeometry.point(
                   normalized: remoteCursor,
                   bounds: canvasSize,
                   pixelSize: model.capturePixelSize,
                   zoom: effectiveZoom,
                   pan: pan
               ) {
                Image(systemName: "cursorarrow")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.9), radius: 0, x: 1.5, y: 1.5)
                    .frame(width: 32, height: 32, alignment: .topLeading)
                    .overlay(alignment: .bottomTrailing) {
                        if showsMacPointerHint { macPointerHint.offset(x: 44, y: 14).transition(.opacity) }
                    }
                    // The symbol's tip is drawn about 3 pt in from its top-left corner (measured at this size and weight), so without this the arrow pointed below and right of the Mac's pointer.
                    .position(x: point.x + 16 - 3, y: point.y + 16 - 2.75)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .ignoresSafeArea()
        .task(id: macPointerMoves) {
            guard macPointerMoves > 0 else { return }
            withAnimation(Motion.tap) { showsMacPointerHint = true }
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.tap) { showsMacPointerHint = false }
        }
    }

    /// Says the pointer is moving under a hand on the Mac, so a cursor that moves by itself is not mistaken for the phone.
    private var macPointerHint: some View {
        Label("Mac", systemImage: "laptopcomputer")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(.black.opacity(0.55)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 1))
            .fixedSize()
    }

    var pictureScale: PictureScale {
        PictureScale(
            scalesToFill: scalesToFill,
            // Portrait has no margin: the pill and dock sit above and below the middle, and an arrangement's canvas is a band across it. Between the landscape rails the canvas is already clear of them.
            inset: deviceIsLandscape && pictureSideInsets == nil ? ChromeMetrics.pictureInset : 0
        )
    }

    /// In Fill the zoom rides on top of the fill scale: with `max(zoom, fill)` a pinch did nothing until the picture was magnified past the fill.
    var effectiveZoom: CGFloat {
        pictureBaseScale * zoom
    }

    var pictureBaseScale: CGFloat {
        pictureScale.base(pixelSize: model.capturePixelSize ?? .zero, in: canvasSize)
    }
}

struct PausedCardKey: Equatable {
    let isWaitingForPicture: Bool
    let connection: ObjectIdentifier?
}
