import SwiftUI
import UIKit

/// The connecting arc, turned by Core Animation: drawn by SwiftUI's clock it froze whenever the main thread was busy setting the session up.
struct ConnectSpinnerArc: UIViewRepresentable {
    /// The arc's length at the top of a breath, as a part of the circle.
    let length: Double
    let lineWidth: CGFloat
    /// One turn, in seconds.
    let turnSeconds: Double

    func makeUIView(context: Context) -> ArcView { ArcView() }

    func updateUIView(_ view: ArcView, context: Context) {
        view.show(length: length, lineWidth: lineWidth, turnSeconds: turnSeconds)
    }

    final class ArcView: UIView {
        private let arc = CAShapeLayer()
        private var length = 0.0
        private var turnSeconds = 1.0

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            arc.fillColor = nil
            arc.strokeColor = UIColor.white.cgColor
            arc.lineCap = .round
            layer.addSublayer(arc)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        func show(length: Double, lineWidth: CGFloat, turnSeconds: Double) {
            let changed = abs(length - self.length) > 0.005 || turnSeconds != self.turnSeconds
            self.length = length
            self.turnSeconds = turnSeconds
            arc.lineWidth = lineWidth
            if changed { animate() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            arc.bounds = bounds
            arc.position = CGPoint(x: bounds.midX, y: bounds.midY)
            arc.path = UIBezierPath(
                arcCenter: CGPoint(x: bounds.midX, y: bounds.midY), radius: bounds.width / 2,
                startAngle: -.pi / 2, endAngle: 3 * .pi / 2, clockwise: true
            ).cgPath
            CATransaction.commit()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { animate() }
        }

        private func animate() {
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.fromValue = 0
            turn.toValue = 2 * Double.pi
            turn.duration = turnSeconds
            // The tail catches up with the head and falls behind again, so the arc breathes as it travels.
            let breath = CABasicAnimation(keyPath: "strokeEnd")
            breath.fromValue = length * 0.44
            breath.toValue = length
            breath.duration = turnSeconds * 0.8
            breath.autoreverses = true
            breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            arc.strokeEnd = length
            for animation in [turn, breath] {
                animation.repeatCount = .infinity
                animation.isRemovedOnCompletion = false
                animation.beginTime = sharedStart(period: animation.autoreverses ? animation.duration * 2 : animation.duration)
                arc.add(animation, forKey: animation.keyPath)
            }
        }

        /// Counted from the clock rather than from now, so a spinner that replaces another carries on from the same angle instead of starting over.
        private func sharedStart(period: Double) -> CFTimeInterval {
            let now = arc.convertTime(CACurrentMediaTime(), from: nil)
            return now - now.truncatingRemainder(dividingBy: period)
        }
    }
}
