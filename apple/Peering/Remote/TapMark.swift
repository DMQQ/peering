import UIKit

/// A small ring that shows where a tap on the picture landed, then fades.
final class TapMark: UIView {
    private static let diameter: CGFloat = 40

    static func show(at point: CGPoint, in surface: UIView) {
        let mark = TapMark(frame: CGRect(x: 0, y: 0, width: diameter, height: diameter))
        mark.center = point
        surface.addSubview(mark)
        if !UIAccessibility.isReduceMotionEnabled {
            mark.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
            UIView.animate(withDuration: 0.18, delay: 0, options: .curveEaseOut) { mark.transform = .identity }
        }
        UIView.animate(withDuration: 0.25, delay: 0.4, options: .curveEaseIn) {
            mark.alpha = 0
        } completion: { _ in
            mark.removeFromSuperview()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = UIColor.white.withAlphaComponent(0.3)
        layer.cornerRadius = frame.width / 2
        layer.borderWidth = 2
        layer.borderColor = UIColor.white.cgColor
        // A dark edge, so the ring reads on a white window as well.
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.45
        layer.shadowRadius = 1
        layer.shadowOffset = .zero
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }
}
