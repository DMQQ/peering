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
            .task(id: CaretFollowTrigger(caret: model.fieldCaret, visibleBottom: keyboardBarTop, isTyping: showsKeyboardBar)) {
                // The keyboard bar reports its top on every frame of its slide: placing the picture once it rests is one move, not thirty.
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                followCaret()
            }
            // A panel opening takes the keyboard's place and lifts the picture at once, which would cut a slower way back short.
            .onChange(of: showsKeyboardBar) { _, shown in if !shown { endCaretFollow(animated: openPanel == nil) } }
            // Another source resets the zoom, so there is nothing to give back; a resize (a quality lane switch) keeps it.
            .onChange(of: model.picture) { previous, current in
                guard let previous, let current, previous.change(to: current) == .replaced else { return }
                caretFollow = nil
            }
    }

    /// The user moved the picture: following stops until the keyboard closes, and the picture is left where they put it.
    func releaseCaretFollow() {
        guard caretFollow?.isReleased == false else { return }
        caretFollow?.isReleased = true
        panAnimation?.cancel()
    }

    private func followCaret() {
        let enabled = UserDefaults.standard.object(forKey: PreferenceKeys.zoomsToTextFields) as? Bool ?? true
        guard enabled, showsKeyboardBar, keyboardBarTop > 0, let caret = model.fieldCaret,
              caretFollow?.isReleased != true, transition == nil, !isPinchingPicture, !model.isShowingMosaic
        else { return }
        let top = SceneInsets.shared.top
        let follow = CaretFollow(
            canvas: canvasSize,
            pixelSize: model.capturePixelSize,
            pointSize: model.capturePointSize,
            baseScale: pictureBaseScale,
            visible: CGRect(x: 0, y: top, width: canvasSize.width, height: keyboardBarTop - top),
            margin: panMargin
        )
        guard let target = follow.viewport(showing: caret, from: PictureViewport(zoom: zoom, pan: pan)) else { return }
        if caretFollow == nil {
            caretFollow = CaretFollowing(saved: PictureViewport(zoom: zoom, pan: CGSize(width: pan.width, height: pan.height + keyboardLiftApplied)))
            keyboardLiftApplied = 0
        }
        animateViewport(to: target, duration: 0.35)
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
