import Foundation
import PeeringKit

extension SleepPreventionController {
    static let preventLidCloseSleepKey = "preventLidCloseSleep"
    static let keepAwakeOnBatteryKey = "keepAwakeOnBattery"
    static let scheduleEnabledKey = "keepAwakeScheduleEnabled"
    static let scheduleStartHourKey = "keepAwakeScheduleStartHour"
    static let scheduleEndHourKey = "keepAwakeScheduleEndHour"

    static let defaultStartHour = 7
    static let defaultEndHour = 23

    static let scheduleInterval: TimeInterval = 60

    /// Asked late on purpose: the last disconnect is often not somebody leaving (an app switch, a dropped connection), so asking at once was a reaction and two hours later is a reminder.
    static let promptGrace: Duration = .seconds(7200)

    /// The line under the keep-awake switch: what the Mac is running on, so the switch's behaviour is not a surprise.
    var powerStatusText: String {
        let percent = powerSource.batteryPercent.map { " · \($0)%" } ?? ""
        switch powerSource.supply {
        case .adapter where powerSource.batteryPercent == nil: return String(localized: "Plugged in")
        case .adapter where powerSource.isCharging: return String(localized: "Charging") + percent
        case .adapter: return String(localized: "Plugged in, not charging") + percent
        case .battery: return String(localized: "On battery") + percent
        }
    }

    /// The switches stay where the user put them after a release, so the pane would show Keep Mac awake on over a sleeping Mac; this sentence explains why.
    var keepAwakeWithheldExplanation: String? {
        guard keepAwakeWithheld, preventLidCloseSleep || lidClose.isOn else { return nil }
        switch withholding {
        case .onBattery:
            return String(localized: "On battery, so this Mac sleeps on its own. It holds again when plugged in, or when you turn on keeping awake on battery.")
        case .releasedByUser:
            return String(localized: "Let go when you said so. This Mac sleeps on its own from now on, and holds again when a device connects or you touch one of these switches.")
        case .hostStopped:
            return String(localized: "Hosting is stopped, so this Mac sleeps on its own. It holds again when you start hosting.")
        case .outsideHours(let resumesAtHour):
            let start = String(format: "%02d:00", resumesAtHour)
            return String(localized: "Outside the hours you set, so this Mac sleeps on its own. It holds again at \(start), or as soon as a device connects.")
        case nil:
            return nil
        }
    }
}
