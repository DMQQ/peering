import PeeringKit
import UserNotifications
import os

/// The notification the paywall's timeline promises.
enum TrialReminderScheduler {
    private static let log = Logger(subsystem: "pl.dmq.peering", category: "trial")

    static func schedule(trialDays: Int, from start: Date = .now) async {
        guard let date = TrialReminder.fireDate(start: start, trialDays: trialDays) else { return }
        let center = UNUserNotificationCenter.current()
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else { return }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Your free trial ends soon")
            content.body = String(localized: "Two days are left. Cancel in Settings if you do not want to be charged.")
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
            try await center.add(UNNotificationRequest(identifier: "trial-ends", content: content, trigger: trigger))
        } catch {
            log.error("the trial reminder was not scheduled: \(error.localizedDescription)")
        }
    }
}
