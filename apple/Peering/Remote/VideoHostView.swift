import AVFoundation
import AVKit
import CoreMedia
import CoreVideo
import Foundation
import PeeringKit
import Observation
import RemoteCore
import SwiftUI
import VideoToolbox
import os

/// A plain container, so the picture can be moved without moving the layer PiP mirrors.
final class VideoHostView: UIView {
    /// Carries the zoom and pan, never touched by SwiftUI. A subview of its own because SwiftUI sets the representable's frame and UIKit answers by shrinking `bounds` until `bounds × transform` equals it, undoing every pinch on the next layout.
    /// A translation is not compensated, so panning looked fine while zoom was broken.
    let contentView = UIView()

    /// The window's rectangle. Not this view's own bounds: the keyboard closing animates this height and the picture swayed re-fitting into each step.
    let clipView: UIView = {
        let view = UIView()
        view.clipsToBounds = true
        return view
    }()

    let displayView = VideoDisplayView()

    /// The room the picture leaves at each side of the window. Padding the SwiftUI view does nothing here: the picture is placed by the window's rectangle.
    var sideInsets = UIEdgeInsets.zero

    /// Told the clip rectangle and the window's bounds after each layout, for the session log.
    var onLayout: ((_ clip: CGRect, _ window: CGRect?) -> Void)?

    /// The outgoing picture, still, under the live one. A source change cannot be made atomic (the layer swaps contents on the render server's clock, the transform is written by the main thread), so the outgoing picture is held at its own scale and cross-faded, and the mismatched pair is never drawn.
    /// An image, not a second decoder: a decoder needs reference frames, so it showed a run's first frame until it caught up. See ``VideoRenderer/displayedPicture()``.
    let stillContentView = UIView()
    let stillView: UIView = {
        let view = UIView()
        // Same fit as the display layer, so rects computed from a pixel size land on the picture exactly.
        view.layer.contentsGravity = .resizeAspect
        // Clear, not black: black bars would cover neighbouring tiles when shrunk into one.
        return view
    }()
    let softenedLayer: CALayer = {
        let layer = CALayer()
        layer.contentsGravity = .resizeAspect
        layer.opacity = 0
        return layer
    }()
    let backdropContentView = UIView()
    let backdropView: UIView = {
        let view = UIView()
        view.layer.contentsGravity = .resizeAspect
        return view
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        // One element for the whole picture, so VoiceOver can say what the black rectangle under the controls is.
        isAccessibilityElement = true
        accessibilityTraits = .image
        // The scaled content view paints outside the bounds unless clipped, and sublayers are not clipped by default. The clip is ``clipView``.
        addSubview(clipView)

        // Under the live one and sized the same: it is what stays on screen when the live layer fades out.
        for (container, display) in [(backdropContentView, backdropView), (stillContentView, stillView), (contentView, displayView)] {
            container.frame = bounds
            clipView.addSubview(container)
            display.frame = container.bounds
            display.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            container.addSubview(display)
        }
        stillView.layer.addSublayer(softenedLayer)
        stillContentView.alpha = 0
        backdropContentView.isHidden = true
    }

    /// Sized through `bounds` and `center`, never `frame`: UIKit answers a frame set on a transformed view by shrinking bounds, which undid every zoom.
    override func layoutSubviews() {
        super.layoutSubviews()
        clipView.frame = window.map { convert($0.bounds, from: $0) } ?? bounds
        // The clip keeps the whole window, so a zoomed picture still runs under the rails.
        let picture = clipView.bounds.inset(by: sideInsets)
        for container in [backdropContentView, stillContentView, contentView] {
            container.bounds = CGRect(origin: .zero, size: picture.size)
            container.center = CGPoint(x: picture.midX, y: picture.midY)
        }
        onLayout?(clipView.frame, window?.bounds)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }
}
