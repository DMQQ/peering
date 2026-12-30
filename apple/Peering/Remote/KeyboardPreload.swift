import UIKit

/// iOS loads its keyboard the first time a field takes the focus, on the main thread: 0.2 to 0.8 seconds that froze the zoom to the first text field tapped. Paid once here instead, while nothing on screen is moving.
@MainActor
enum KeyboardPreload {
    private static var isDone = false

    static func runOnce() {
        guard !isDone, let window = DeviceScene.window?.keyWindow, window.rootViewController?.presentedViewController == nil,
              !holdsFocus(window)
        else { return }
        isDone = true
        let field = UITextView(frame: CGRect(x: 0, y: 0, width: 2, height: 2))
        field.alpha = 0
        field.isAccessibilityElement = false
        window.addSubview(field)
        // Taken and given back in one turn of the run loop, so the keyboard never shows.
        field.becomeFirstResponder()
        field.resignFirstResponder()
        field.removeFromSuperview()
    }

    private static func holdsFocus(_ view: UIView) -> Bool {
        view.isFirstResponder || view.subviews.contains(where: holdsFocus)
    }
}
