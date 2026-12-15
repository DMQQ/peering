import SwiftUI
import UIKit

/// The tab grid in a window of its own over the whole app. A full-screen cover slid up from the bottom whatever the transaction said, and hiding the navigation bar under an in-view overlay animated the bar in and out; a window appears at once, so the only movement is the cards'.
@MainActor
final class AgentSwitcherWindow {
    static let shared = AgentSwitcherWindow()

    private var window: UIWindow?
    /// The screen as it was the moment before the grid covered it, which the open chat shrinks from.
    private(set) var openingPicture: UIImage?

    func show(_ content: (UIImage?) -> AnyView) {
        openingPicture = Self.screenshot()
        show(content(openingPicture))
    }

    private static func screenshot() -> UIImage? {
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })?
            .keyWindow
        else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        return UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
    }

    private func show(_ content: AnyView) {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })
        else { return }
        let window = UIWindow(windowScene: scene)
        // Under the transfer toast, which a running transfer keeps in view.
        window.windowLevel = .alert - 1
        window.backgroundColor = .clear
        let host = UIHostingController(rootView: content)
        host.view.backgroundColor = .clear
        window.rootViewController = host
        window.isHidden = false
        self.window = window
    }

    /// Fading out, for when the chosen card has grown to the whole screen: the chat beneath has its bars, which the card does not, and a cut between them showed.
    func hide(fading: Bool = false) {
        guard let closing = window else { return }
        window = nil
        guard fading else {
            closing.isHidden = true
            return
        }
        UIView.animate(withDuration: 0.16, animations: { closing.alpha = 0 }, completion: { _ in closing.isHidden = true })
    }
}
