import AppKit
import PeeringKit
import UserNotifications

/// Tells the owner an update is ready, since the menu-bar app is rarely quit and an update installs on quit. Asks for notification permission only here, when there is something to say, and does without it if refused: the menu bar dot still shows.
@MainActor
final class UpdateNotifier: NSObject, UNUserNotificationCenterDelegate {
    private static let category = "pl.dmq.peering.update"
    private static let restartAction = "restart"
    private static let versionKey = "updateRemindedVersion"
    private static let dateKey = "updateRemindedAt"

    var restart: (() -> Void)?
    var reveal: (() -> Void)?

    override init() {
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let action = UNNotificationAction(identifier: Self.restartAction, title: String(localized: "Restart"))
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: [action], intentIdentifiers: [])
        ])
    }

    func remindIfDue(version: String) async {
        let defaults = UserDefaults.standard
        let last = (defaults.string(forKey: Self.versionKey)).map {
            UpdateReminder.Reminded(version: $0, at: defaults.object(forKey: Self.dateKey) as? Date ?? .distantPast)
        }
        guard UpdateReminder.isDue(version: version, last: last, now: .now) else { return }
        let center = UNUserNotificationCenter.current()
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            status = (try? await center.requestAuthorization(options: [.alert])) == true ? .authorized : .denied
        }
        guard status == .authorized else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Peering update ready")
        content.body = String(localized: "Version \(version) is downloaded. Restart Peering to finish the update.")
        content.categoryIdentifier = Self.category
        do {
            try await center.add(UNNotificationRequest(identifier: Self.category, content: content, trigger: nil))
            defaults.set(version, forKey: Self.versionKey)
            defaults.set(Date.now, forKey: Self.dateKey)
        } catch {
            Analytics.failed(error, in: .update)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let action = response.actionIdentifier
        nonisolated(unsafe) let done = completionHandler
        Task { @MainActor in
            if action == Self.restartAction { restart?() } else { reveal?() }
            done()
        }
    }
}
