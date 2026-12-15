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
        /// Where the glide is heading; a new caret moves it without stopping the glide.
        var target: PictureViewport?
        var isGliding = false
    }

    /// The glide's spring, in seconds: short enough to keep up with typing, long enough that each keystroke's step melts into one movement.
    private static let caretGlideResponse = 0.42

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

    /// A caret that jumps is followed only once it stays put: a terminal app redrawing its screen parks the cursor for a moment, and following each of those swung the picture.
    /// Before the first placement the wait covers the keyboard's end frame and the bar's first layout landing a frame or two apart; after it, typing is followed at once.
    private var caretSettleTime: Duration {
        guard let following = caretFollow else { return .milliseconds(50) }
        guard let followed = following.followedCaret, let caret = model.fieldCaret,
              CaretFollow.isJump(from: followed, to: caret)
        else { return .zero }
        return .milliseconds(250)
    }

    /// The user moved the picture: following stops until the keyboard closes, and the picture is left where they put it.
    func releaseCaretFollow() {
        guard caretFollow?.isReleased == false else { return }
        caretFollow?.isReleased = true
        panAnimation?.cancel()
    }

    private func followCaret() {
        let enabled = UserDefaults.standard.object(forKey: PreferenceKeys.zoomsToTextFields) as? Bool ?? true
        let top = SceneInsets.shared.top
        let bottom = restingKeyboardBarTop
        guard enabled, showsKeyboardBar, bottom > top, let caret = model.fieldCaret,
              caretFollow?.isReleased != true, transition == nil, !isPinchingPicture, !model.isShowingMosaic
        else { return }
        let follow = CaretFollow(
            canvas: canvasSize,
            pixelSize: model.capturePixelSize,
            pointSize: model.capturePointSize,
            baseScale: pictureBaseScale,
            visible: CGRect(x: 0, y: top, width: canvasSize.width, height: bottom - top)
        )
        let target = follow.viewport(showing: caret, from: PictureViewport(zoom: zoom, pan: pan))
        if target != nil, caretFollow == nil {
            caretFollow = CaretFollowing(saved: PictureViewport(zoom: zoom, pan: CGSize(width: pan.width, height: pan.height + keyboardLiftApplied)))
            keyboardLiftApplied = 0
        }
        caretFollow?.followedCaret = caret
        guard let target else { return }
        caretFollow?.target = target
        glideToCaretTarget()
    }

    /// Moves the picture a frame at a time on a spring until it rests on the target, taking up each new target on the way with the speed it already has: started afresh for every caret, the picture stepped along in small separate moves.
    private func glideToCaretTarget() {
        if caretFollow?.isGliding == true, panAnimation?.isCancelled == false { return }
        caretFollow?.isGliding = true
        panAnimation?.cancel()
        panAnimation = Task { @MainActor in
            defer { caretFollow?.isGliding = false }
            var zoomChase = SpringChase(value: Double(zoom))
            var acrossChase = SpringChase(value: Double(pan.width))
            var downChase = SpringChase(value: Double(pan.height))
            var last = ContinuousClock.now
            while let target = caretFollow?.target, !isPinchingPicture {
                try? await Task.sleep(for: .milliseconds(8))
                guard !Task.isCancelled else { return }
                let now = ContinuousClock.now
                let seconds = (now - last) / .seconds(1)
                last = now
                zoomChase.step(toward: Double(target.zoom), by: seconds, response: Self.caretGlideResponse)
                acrossChase.step(toward: Double(target.pan.width), by: seconds, response: Self.caretGlideResponse)
                downChase.step(toward: Double(target.pan.height), by: seconds, response: Self.caretGlideResponse)
                let settled = zoomChase.hasSettled(at: Double(target.zoom), within: 0.001)
                    && acrossChase.hasSettled(at: Double(target.pan.width), within: 0.25)
                    && downChase.hasSettled(at: Double(target.pan.height), within: 0.25)
                zoom = settled ? target.zoom : CGFloat(zoomChase.value)
                pan = settled ? target.pan : CGSize(width: acrossChase.value, height: downChase.value)
                if settled { return }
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
