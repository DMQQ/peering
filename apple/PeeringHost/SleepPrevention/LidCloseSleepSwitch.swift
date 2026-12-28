import Foundation
import Observation
import PeeringKit
import RemoteCore
import os

private let hostLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

/// The switch for "keep running with the lid closed".
///
/// The only public setting that survives a closed lid is pmset -a disablesleep: administrator rights, and it persists through a crash and reboot.
/// Applied through a scoped sudoers rule so the password is asked once (see LidCloseSleep); undone on quit (restoreForQuit()) and re-examined at launch (adoptSettingAtLaunch()) because a crash skips the undo.
@MainActor
@Observable
final class LidCloseSleepSwitch {
    /// A minute against a ten per cent threshold.
    private static let batteryCheckInterval: TimeInterval = 60

    /// What the switch needs of the keep-awake schedule it sits under.
    struct Schedule {
        /// The switch was touched, so a release asked for earlier is spent.
        let switchTouched: @MainActor () -> Void
        /// Outside its window the schedule hands the machine straight back.
        let apply: @MainActor () async -> Void
    }

    /// The intention, not the reading: SleepDisabled in pmset -g can disagree after a crash (see adoptSettingAtLaunch()).
    private(set) var isOn = HostDefaults.standard.keepRunningWithLidClosed.value
    private(set) var isBusy = false
    private(set) var failure: String?

    private let setting = SleepDisabledSetting()
    @ObservationIgnored private var batteryWatchdog: Task<Void, Never>?
    @ObservationIgnored private weak var log: HostLogging?
    @ObservationIgnored private var schedule: Schedule?

    var systemState: LidCloseSleep.SleepDisabledState? { setting.state }
    var ruleInstalled: Bool? { setting.ruleInstalled }

    func attach(log: HostLogging, schedule: Schedule) {
        self.log = log
        self.schedule = schedule
    }

    private func record(_ message: LocalizedStringResource, level: HostLogEntry.Level = .info) {
        log?.record(message, level: level)
    }

    /// The stored intention is written only once the machine has actually changed; the claim on the setting moves with the command itself, in SleepDisabledSetting.
    func set(_ wanted: Bool) async {
        guard !isBusy else { return }
        schedule?.switchTouched()
        isBusy = true
        defer {
            isBusy = false
            // On every exit, not at each return point, so the watchdog always moves with the switch.
            updateBatteryWatchdog()
        }
        failure = nil

        // The rule first: it makes the command below silent and is the only part that costs a password.
        if wanted, !(await ensureRule()) { return }

        switch await setting.apply(wanted) {
        case .cancelled:
            return
        case .failed(let message):
            failure = message
            record("Could not change lid-close sleep prevention: \(message)", level: .failure)
            return
        case .alreadyThere:
            // The switch follows the intention but the claim does not: a setting found on stays whoever's it was, so one that is not this app's is never undone by quit, the schedule or a launch.
            store(wanted)
            recordSettingFoundInPlace(wanted)
            return
        case .applied:
            break
        }

        // Read after the change, not assumed: the switch is a request.
        await setting.readState()
        store(wanted)
        record(wanted
            ? "Lid-close sleep prevention on; this Mac stays up with the lid shut, on battery included"
            : "Lid-close sleep prevention off; this Mac sleeps on a closed lid again")

        // Then the schedule gets its say, which outside its window hands the machine straight back.
        await schedule?.apply()
    }

    private func store(_ wanted: Bool) {
        isOn = wanted
        HostDefaults.standard.keepRunningWithLidClosed.set(wanted)
    }

    private func recordSettingFoundInPlace(_ wanted: Bool) {
        guard wanted else {
            // Off already, so a claim left from an earlier run describes nothing; kept, it would make a later quit undo a setting somebody else turns on.
            setting.dropClaim()
            record("This Mac was already sleeping normally on a closed lid", level: .info)
            return
        }
        record(setting.isClaimed
            ? "This Mac is still set to stay up with the lid closed"
            : "This Mac was already set to stay up with the lid closed, and not by Peering; it is being left as it was found",
            level: .info)
    }

    /// The backstop the other paths cannot be: a Mac shut in a bag at ninety per cent has no quit, relaunch or user coming.
    private func updateBatteryWatchdog() {
        batteryWatchdog?.cancel()
        batteryWatchdog = nil
        guard isOn else { return }

        batteryWatchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.batteryCheckInterval))
                guard let self, !Task.isCancelled, self.isOn else { return }

                let state = await LidCloseSleepControl.batteryState()
                // Only a setting this app turned on: one found on and left as found is not this check's to undo.
                guard LidCloseSleep.batteryIsLow(state), self.setting.allowsUnasked(disabling: false) else { continue }

                // Through the ordinary path, not pmset behind the switch's back, so the switch, marker and machine move together.
                await self.set(false)
                self.record(
                    "Battery is down to \(LidCloseSleep.batteryFloor)%, so this Mac sleeps normally again. Kept awake with the lid shut it would have run the battery flat rather than sleeping through the last of it.",
                    level: .info
                )
                return
            }
        }
    }

    func enable() async {
        await set(true)
    }

    func checkRule() async {
        await setting.checkRule()
    }

    func removeRule() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        failure = nil

        switch await setting.removeRule() {
        case .cancelled:
            return
        case .failed(let message):
            failure = message
            record("Could not remove the administrator sleep rule: \(message)", level: .failure)
        case .done:
            store(false)
            updateBatteryWatchdog()
            record("Administrator sleep rule removed; this Mac sleeps on a closed lid again")
        }
    }

    /// The schedule's say over the machine setting, on its clock. See KeepAwakeHold.sleepDisabledChange.
    func followSchedule(inForce: Bool) async {
        // Compared against the cached reading, not re-read: this runs on a clock and pmset -g is a subprocess. Every path that moves the setting updates the cache, and the pane re-reads on open.
        guard let disabled = KeepAwakeHold.sleepDisabledChange(
            inForce: inForce, runsWithLidClosed: isOn, ruleInstalled: setting.ruleInstalled, state: setting.state, claimHeld: setting.isClaimed
        ) else { return }
        if case .failed(let message) = await setting.change(disabled) {
            hostLog.notice("""
                schedule could not move lid-close sleep to \(disabled, privacy: .public): \
                \(message, privacy: .public)
                """)
        }
        await setting.readState()
    }

    /// The `disablesleep` this app set outlives the process, so quitting gives it back. The watchdog first, so a check in flight cannot put the switch back on.
    func restoreForQuit() {
        batteryWatchdog?.cancel()
        batteryWatchdog = nil
        let changesDrained = LidCloseSleepControl.finishSilentChangesForQuit()
        setting.restoreIfOursForQuit(changesDrained: changesDrained)
    }

    /// Taking the app off this Mac: one administrator prompt for everything root owns, or the silent restore when root owns nothing.
    func undoForRemoval(cancellingDailyWake: Bool) async -> LidCloseSleepControl.Outcome {
        guard setting.ruleInstalled == true || isOn || cancellingDailyWake else {
            setting.restoreIfOursForQuit(changesDrained: true)
            return .done
        }
        return await setting.undoEverything(cancellingDailyWake: cancellingDailyWake)
    }

    /// The crash path: a clean quit undoes the setting and clears the marker, a crash does neither and disablesleep survives. The answers are in LidCloseSleep/launchAction(systemState:setByThisApp:isPreferred:), unit-tested because undoing someone else's setting cannot be reproduced by crashing a process.
    func adoptSettingAtLaunch() async {
        // Kept so the row can say when the machine disagrees with the switch.
        let state = await setting.readState()

        // Drop a claim about a setting that is gone: a stale marker plus another tool later setting disablesleep reads as on and ours, and quit would turn that tool's setting off. Not on .unknown, or a failed reading would orphan a Mac unable to sleep.
        if LidCloseSleep.shouldForgetOwnership(systemState: state) { setting.dropClaim() }

        // Also at launch because the menu bar draws the same switch; sudo -n -l cannot raise a dialog and costs milliseconds.
        await setting.checkRule()

        switch LidCloseSleep.launchAction(systemState: state, setByThisApp: setting.isClaimed, isPreferred: isOn) {
        case .keep:
            record("This Mac is still set to stay up with the lid closed")
        case .restore:
            // A failure keeps the claim, so the next launch or quit tries again.
            switch await setting.change(false) {
            case .done:
                // Re-read after the change: the earlier reading predates it, and assuming would show a restored Mac as still disabled.
                await setting.readState()
                record("Sleep was still disabled by Peering from a previous run; this Mac sleeps on a closed lid again")
            case .failed(let message):
                failure = message
                // Two sentences: the command's own words have no full stop.
                record("This Mac still will not sleep with the lid closed. Switching the row off and on again in Settings is the repair. The command said: \(message)", level: .failure)
            case .cancelled:
                break
            }
        case .reapply:
            switch await setting.change(true) {
            case .done:
                // Without this the cached reading stays at the .off that made the re-apply necessary.
                await setting.readState()
                record("Lid-close sleep prevention re-applied; it had been cleared on this Mac since the last run")
            case .failed(let message):
                failure = message
                record("Lid-close sleep prevention is switched on but not in force: \(message)", level: .failure)
            case .cancelled:
                break
            }
        case .leaveAlone:
            // Not ours to undo, and saying so is the point: nothing else explains why a Mac stopped sleeping on its lid.
            record("This Mac has sleep disabled and Peering did not do it, so it is being left alone")
        case .none:
            break
        }

        // After every path above: a setting that survived a crash means a Mac up with its lid shut since before this process, when a battery check matters most.
        updateBatteryWatchdog()

        // A second schedule pass now the rule has been read: the first runs at launch while the rule is unread and will not touch the machine setting. It also restores assertions, which do not survive the process.
        await schedule?.apply()
    }

    /// Checked after installing and assumed false when sudo will not say: the file is written by another process as root, so only sudo knows.
    private func ensureRule() async -> Bool {
        // The cache is re-checked: the file may have been removed since the pane opened, and trusting it would skip the install prompt and then fail the command with a raw sudo refusal.
        if setting.ruleInstalled == true {
            await setting.checkRule()
            if setting.ruleInstalled == true { return true }
        }

        switch await LidCloseSleepControl.installRule(user: LidCloseSleepControl.invokingUserName) {
        case .cancelled:
            return false
        case .failed(let message):
            failure = message
            record("Could not install the administrator sleep rule: \(message)", level: .failure)
            return false
        case .done:
            await setting.checkRule()
            guard setting.ruleInstalled == true else {
                failure = String(localized: "The rule was written, but sudo does not report it. This Mac has not been changed.")
                record("The administrator sleep rule was installed but does not take effect", level: .failure)
                return false
            }
            record("Administrator sleep rule installed, granting two pmset commands and nothing else")
            return true
        }
    }
}
