import Foundation
import Observation
import RemoteCore

/// The daily wake: pmset writes it into the machine schedule, which fires with nothing running. Wake-on-LAN cannot help a phone arriving over the relay.
@MainActor
@Observable
final class DailyWake {
    static let hourKey = "wakeScheduleHour"

    private(set) var hour: Int? = UserDefaults.standard.object(forKey: DailyWake.hourKey) as? Int
    private(set) var isBusy = false
    private(set) var failure: String?

    /// Read first because pmset allows one repeating pair and setting ours replaces whatever was there.
    private(set) var otherScheduledEvents: [String] = []

    private(set) var idleSleepMinutes: Int?

    @ObservationIgnored private weak var log: HostLogging?

    func attach(log: HostLogging) {
        self.log = log
    }

    private func record(_ message: LocalizedStringResource, level: HostLogEntry.Level = .info) {
        log?.record(message, level: level)
    }

    /// Both are pmset reads, done together off the main thread and again whenever the row appears, to show hand edits.
    func refreshPowerReadings() async {
        otherScheduledEvents = await LidCloseSleepControl.scheduledEvents()
        idleSleepMinutes = await LidCloseSleepControl.idleSleepMinutes()
    }

    /// nil clears it. The prompt is by design: a wake time is rarely changed, so it uses the system dialog rather than widening the standing sudoers rule to pmset repeat.
    func set(hour: Int?) async {
        Analytics.track(.wakeScheduleChanged)
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        failure = nil

        let outcome: LidCloseSleepControl.Outcome
        if let hour {
            outcome = await LidCloseSleepControl.setWakeSchedule(hour: hour)
        } else {
            outcome = await LidCloseSleepControl.clearWakeSchedule()
        }

        switch outcome {
        case .done:
            self.hour = hour
            // nil removes the key; the read at launch expects that, not a sentinel.
            UserDefaults.standard.set(hour, forKey: Self.hourKey)
            if let hour {
                record("This Mac will wake itself at \(String(LidCloseSleep.hourString(hour).prefix(5))) every day")
            } else {
                record("The daily wake is off; this Mac sleeps until something wakes it")
            }
        case .cancelled:
            return
        case .failed(let message):
            failure = message
            record("Could not change the wake schedule: \(message)", level: .failure)
        }

        await refreshPowerReadings()
    }
}
