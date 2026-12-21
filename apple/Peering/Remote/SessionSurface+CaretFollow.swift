import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    /// The picture following the Mac's text caret while the keyboard is up.
    struct CaretFollowing: Equatable {
        /// Where the picture was before, without the keyboard's lift: what closing the keyboard gives back.
        let saved: PictureViewport
        /// The user moved the picture since: it stays where they put it until the keyboard closes.
        var isReleased = false
        /// The caret the picture last answered to, nil again when focus moves to another field.
        var followedCaret: NormalizedPoint?
        /// Where the picture is gliding to or rests.
        var target: PictureViewport?
        /// The glide moving the picture toward `target`, while one runs.
        var glide: UUID?
    }

    private struct CaretFollowTrigger: Equatable {
        let caret: NormalizedPoint?
        let visibleBottom: CGFloat
        let isTyping: Bool
    }

    /// Rides on the hidden typing field: one more modifier on the surface's body put it past what the compiler type-checks in time.
    var hiddenTypingFieldWithCaretFollower: some View {
        hiddenTypingField.background { caretFollower }
    }

    /// An empty view that carries the handlers, so they sit here and not in the surface's body.
    private var caretFollower: some View {
        Color.clear
            .allowsHitTesting(false)
            .task(id: CaretFollowTrigger(caret: model.fieldCaret, visibleBottom: restingKeyboardBarTop, isTyping: showsKeyboardBar)) {
                try? await Task.sleep(for: caretSettleTime)
                guard !Task.isCancelled else { return }
                followCaret()
            }
            // The phone clears the caret when focus moves: the next field's caret is a move to follow at once, not a jump to wait out.
            .onChange(of: model.fieldCaret) { _, caret in if caret == nil { caretFollow?.followedCaret = nil } }
            // A panel opening takes the keyboard's place and lifts the picture at once, which would cut a slower way back short.
            .onChange(of: showsKeyboardBar) { _, shown in if !shown { endCaretFollow(animated: openPanel == nil) } }
            // Another source resets the zoom, so there is nothing to give back; a resize (a quality lane switch) keeps it.
            .onChange(of: model.picture) { previous, current in
                guard let previous, let current, previous.change(to: current) == .replaced else { return }
                caretFollow = nil
            }
    }

    /// Where the keyboard bar's top will come to rest. The keyboard's end frame is known as it starts to rise, so the picture moves with it rather than after it; the bar's own top passes through every point on the way.
    private var restingKeyboardBarTop: CGFloat {
        guard keyboardOverlap > 0, keyboardBarHeight > 0 else { return keyboardBarTop }
        return canvasSize.height - keyboardOverlap - keyboardBarHeight
    }

    private var caretSettleTime: Duration {
        CaretFollow.delay(before: model.fieldCaret, followed: caretFollow?.followedCaret, isFollowing: caretFollow != nil)
    }

    /// The user moved the picture: following stops until the keyboard closes, and the picture is left where they put it.
    func releaseCaretFollow() {
        guard caretFollow?.isReleased == false else { return }
        caretFollow?.isReleased = true
        panAnimation?.cancel()
    }

    /// The button's answer to having moved the picture oneself: following takes the caret up again from where it is now.
    func resumeCaretFollow() {
        guard caretFollow?.isReleased == true else { return }
        caretFollow?.isReleased = false
        caretFollow?.followedCaret = nil
        followCaret()
    }

    /// The button sits just above the keyboard bar, found from the bar's own position on screen so it holds wherever this view's edges are. The layer takes no touches itself: the picture below stays under the fingers.
    var caretResumeLayer: some View {
        GeometryReader { proxy in
            let barTop = keyboardBarTop - proxy.frame(in: .global).minY
            if caretFollow?.isReleased == true, showsKeyboardBar, keyboardBarTop > 0 {
                caretResumeButton
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.top, max(0, barTop - Self.caretResumeHeight - 10))
            }
        }
    }

    private static var caretResumeHeight: CGFloat { 40 }

    private var caretResumeButton: some View {
        Button {
            withAnimation(Motion.settle) { resumeCaretFollow() }
        } label: {
            Label(String(localized: "Follow cursor"), systemImage: "text.cursor")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(height: Self.caretResumeHeight)
                .glassSurface(in: Capsule(), interactive: true)
                .contentShape(Capsule())
        }
        .buttonStyle(RailButtonStyle(scale: 0.96, haptic: true))
        .padding(.trailing, ChromeMetrics.edgeInset)
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
    }

    /// Where the picture stops being covered at the top: under the status pill and the session tabs, which float over it. Measured from the safe area alone, a caret in a browser's address bar was placed under the pill.
    private var typingVisibleTop: CGFloat {
        let chromeBottoms = [chromeFrames[.statusBar], chromeFrames[.sessionTabs]].compactMap { $0?.maxY }
        return max(SceneInsets.shared.top, chromeBottoms.max() ?? 0)
    }

    private func followCaret() {
        let enabled = UserDefaults.standard.object(forKey: PreferenceKeys.zoomsToTextFields) as? Bool ?? true
        let top = typingVisibleTop
        let bottom = restingKeyboardBarTop
        // The open pill reaches far down the picture and closes by itself; the first caret report after it closes is followed.
        guard enabled, showsKeyboardBar, !statusBarExpanded, bottom > top, let caret = model.fieldCaret,
              caretFollow?.isReleased != true, transition == nil, !isPinchingPicture, !model.isShowingMosaic
        else { return }
        let follow = CaretFollow(
            canvas: canvasSize,
            pixelSize: model.capturePixelSize,
            pointSize: model.capturePointSize,
            baseScale: pictureBaseScale,
            visible: CGRect(x: 0, y: top, width: canvasSize.width, height: bottom - top)
        )
        let target = follow.viewport(showing: caret, from: PictureViewport(zoom: zoom, pan: pan), heading: caretFollow?.target)
        if target != nil, caretFollow == nil {
            // A fitted picture goes back to the middle; the keyboard bar's own lift is not part of where it rests.
            let restingY = effectiveZoom <= 1.01 ? 0 : pan.height + keyboardLiftApplied
            caretFollow = CaretFollowing(saved: PictureViewport(zoom: zoom, pan: CGSize(width: pan.width, height: restingY)))
            keyboardLiftApplied = 0
        }
        caretFollow?.followedCaret = caret
        guard let target else { return }
        caretFollow?.target = target
        glideToCaretTarget()
    }

    /// Moves the picture a frame at a time until it rests on the target, taking up each new target on the way. See ``CaretGlide``.
    private func glideToCaretTarget() {
        if caretFollow?.glide != nil, panAnimation?.isCancelled == false { return }
        let glideID = UUID()
        caretFollow?.glide = glideID
        panAnimation?.cancel()
        panAnimation = Task { @MainActor in
            defer { if caretFollow?.glide == glideID { caretFollow?.glide = nil } }
            var glide = CaretGlide(from: PictureViewport(zoom: zoom, pan: pan))
            var last = ContinuousClock.now
            while let target = caretFollow?.target, !isPinchingPicture {
                try? await Task.sleep(for: .milliseconds(8))
                guard !Task.isCancelled else { return }
                let now = ContinuousClock.now
                let step = glide.step(toward: target, by: (now - last) / .seconds(1))
                last = now
                zoom = step.viewport.zoom
                pan = step.viewport.pan
                if step.isSettled { return }
            }
        }
    }

    private func endCaretFollow(animated: Bool) {
        guard let following = caretFollow else { return }
        caretFollow = nil
        guard !following.isReleased else { return }
        if animated {
            animateViewport(to: following.saved)
        } else {
            panAnimation?.cancel()
            zoom = following.saved.zoom
            pan = following.saved.pan
        }
    }
}
