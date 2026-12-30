import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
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
            .onChange(of: model.fieldCaret) { _, caret in if caret == nil { caretFollowedPoint = nil } }
            // The way back and a sheet's lift are both springs, so a panel taking the keyboard's place joins the move home instead of cutting it short.
            .onChange(of: showsKeyboardBar) { _, shown in
                guard !shown else { return }
                caretFollowedPoint = nil
                movePicture { $0.endCaretFollow() }
            }
            // Another source resets the zoom, so following starts over; a resize (a quality lane switch) keeps it.
            .onChange(of: model.picture) { previous, current in
                guard let previous, let current, previous.change(to: current) == .replaced else { return }
                caretFollowedPoint = nil
                movePicture { $0.endCaretFollow() }
            }
    }

    private var caretSettleTime: Duration {
        CaretFollow.delay(before: model.fieldCaret, followed: caretFollowedPoint, isFollowing: picture.isFollowingCaret)
    }

    /// The button's answer to having moved the picture oneself: following takes the caret up again from where it is now.
    func resumeCaretFollow() {
        guard picture.caretIsReleased else { return }
        movePicture { $0.resumeCaretFollow() }
        caretFollowedPoint = nil
        followCaret()
    }

    /// The button sits just above the keyboard bar, found from the bar's own position on screen so it holds wherever this view's edges are. The layer takes no touches itself: the picture below stays under the fingers.
    var caretResumeLayer: some View {
        GeometryReader { proxy in
            let barTop = keyboardBarTop - proxy.frame(in: .global).minY
            if pictureViewport.caretIsReleased, showsKeyboardBar, keyboardBarTop > 0 {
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

    /// Where the picture stops being covered at the top: under the status pill and the session tabs, which float over it upright. Measured from the safe area alone, a caret in a browser's address bar was placed under the pill.
    var typingVisibleTop: CGFloat {
        let chromeBottoms = [chromeFrames[.statusBar], chromeFrames[.sessionTabs]].compactMap { $0?.maxY }
        return PictureVisibleArea.top(safeTop: SceneInsets.shared.top, chromeBottom: chromeBottoms.max(), isSideways: deviceIsLandscape)
    }

    private func followCaret() {
        let enabled = UserDefaults.standard.object(forKey: PreferenceKeys.zoomsToTextFields) as? Bool ?? true
        let top = typingVisibleTop
        let bottom = restingKeyboardBarTop
        // The open pill reaches far down the picture and closes by itself; the first caret report after it closes is followed.
        guard enabled, showsKeyboardBar, !statusBarExpanded, bottom > top, let caret = model.fieldCaret,
              !picture.caretIsReleased, transition == nil, !picture.isPinching, !model.isShowingMosaic
        else { return }
        let follow = CaretFollow(
            canvas: canvasSize,
            pixelSize: model.capturePixelSize,
            pointSize: model.capturePointSize,
            baseScale: pictureBaseScale,
            visible: CGRect(x: 0, y: top, width: canvasSize.width, height: bottom - top)
        )
        let target = follow.viewport(showing: caret, from: picture.drawn, heading: picture.caretGoal)
        caretFollowedPoint = caret
        guard let target else { return }
        movePicture { $0.follow(target) }
    }
}
