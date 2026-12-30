import PeeringKit
import SwiftUI

struct DestructiveConfirmation: ViewModifier {
    @Environment(SessionModel.self) private var model

    func body(content: Content) -> some View {
        // An alert, not a dialog: from iOS 26 a dialog is a popover pointing at what asked, and the dock's card that asks has closed by then.
        content.alert(
            title,
            isPresented: Binding(get: { model.destructiveRequest != nil }, set: { if !$0 { model.destructiveRequest = nil } }),
            presenting: model.destructiveRequest
        ) { request in
            Button(confirmation(request), role: .destructive) { model.perform(request) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text(message)
        }
    }

    private var isMac: Bool { model.hostPlatform == .mac }

    private var title: String {
        switch model.destructiveRequest {
        case .quitApplication(_, let name): String(localized: "Quit \(name)?")
        case .closeWindows(_, let name): String(localized: "Close every window of \(name)?")
        case .quitFrontmost, nil:
            isMac ? String(localized: "Quit the active Mac app?") : String(localized: "Close the active app?")
        }
    }

    private func confirmation(_ request: DestructiveRequest) -> String {
        switch request {
        case .quitFrontmost: isMac ? String(localized: "Send ⌘Q") : String(localized: "Send Alt+F4")
        case .quitApplication: String(localized: "Quit")
        case .closeWindows: String(localized: "Close")
        }
    }

    private var message: String {
        isMac ? String(localized: "The Mac may ask you to save open documents first.") : String(localized: "The app may ask you to save open documents first.")
    }
}
