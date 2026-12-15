import SwiftUI
import UIKit

/// The tab grid in a window of its own over the whole app. A full-screen cover slid up from the bottom whatever the transaction said, and hiding the navigation bar under an in-view overlay animated the bar in and out; a window appears at once, so the only movement is the cards'.
@MainActor
final class AgentSwitcherWindow {
    static let shared = AgentSwitcherWindow()

    private var window: UIWindow?

    func show(_ content: AnyView) {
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

    func hide() {
        window?.isHidden = true
        window = nil
    }
}
