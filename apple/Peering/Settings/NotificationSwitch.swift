import SwiftUI

/// Shows the system's permission, which only iOS can change: turning it either way asks, or opens the app's page in iOS Settings.
struct NotificationSwitch: View {
    @Environment(SessionModel.self) private var model
    /// Where the finger put it, until the answer is known. Without it a switch whose permission did not change stayed where it was flipped to.
    @State private var asked: Bool?

    var body: some View {
        Controls.toggle(String(localized: "Terminal needs you"), systemImage: "bell.badge", isOn: Binding(
            get: { asked ?? model.notificationsAuthorized },
            set: { isOn in
                asked = isOn
                Task {
                    await model.changeNotificationPermission()
                    asked = nil
                }
            }
        ))
    }
}
