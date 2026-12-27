import CoreGraphics
import Foundation
import IOKit.pwr_mgt
import Observation
import PeeringKit
import RemoteCore
import os

private let hostLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

/// What keeping the Mac awake needs of the host around it.
@MainActor
protocol SleepPreventionHost: HostLogging {
    var hasConnectedClient: Bool { get }
}

/// Everything that keeps this Mac awake: the display held lit under a session, the two keep-awake switches and the hours they are held inside, and idle sleep held off while a chat's tool works.
/// The switches record an intention and the schedule decides what is held, even with no schedule set, so a switch flipped at midnight cannot hand back assertions on a Mac with its window shut. See applyKeepAwakeSchedule().
@MainActor
@Observable
final class SleepPreventionController {
    let lidClose = LidCloseSleepSwitch()
    let dailyWake = DailyWake()

    /// "Keep Mac awake". Not the lid-close switch, whatever the stored name says: PreventSystemSleep is what caffeinate -s takes, and macOS reads a closed lid on a different path.
    private(set) var preventLidCloseSleep = UserDefaults.standard.bool(forKey: SleepPreventionController.preventLidCloseSleepKey)

    /// Off unless the user turns it on: a laptop kept awake on its battery in a bag runs down and gets hot.
    private(set) var keepAwakeOnBattery = UserDefaults.standard.bool(forKey: SleepPreventionController.keepAwakeOnBatteryKey)

    /// The switches do not know whether anybody is using the Mac, so left on they hold a laptop awake indefinitely; this adds the when.
    private(set) var keepAwakeScheduleEnabled = UserDefaults.standard.bool(forKey: SleepPreventionController.scheduleEnabledKey)
    private(set) var keepAwakeStartHour =
        UserDefaults.standard.object(forKey: SleepPreventionController.scheduleStartHourKey) as? Int ?? SleepPreventionController.defaultStartHour
    /// Exclusive, 0-23. Lower than the start means the window crosses midnight.
    private(set) var keepAwakeEndHour =
        UserDefaults.standard.object(forKey: SleepPreventionController.scheduleEndHourKey) as? Int ?? SleepPreventionController.defaultEndHour

    /// Kept so the pane can tell a deliberate release from a pmset setting removed by hand, which is the state the recovery path exists for.
    private(set) var keepAwakeWithheld = false

    /// Set rather than shown directly so the pane can raise it; a model must not put up a dialog from nowhere.
    private(set) var asksToReleaseKeepAwake = false

    private(set) var powerSource = PowerSourceMonitor.read()

    /// Kept apart from the switches because a release would be undone within a minute: the schedule re-applies on a clock.
    private var keepAwakeRelease = KeepAwakeRelease.notReleased

    @ObservationIgnored private var powerSourceMonitor: PowerSourceMonitor?
    @ObservationIgnored private var scheduleTask: Task<Void, Never>?
    @ObservationIgnored private var promptTask: Task<Void, Never>?
    @ObservationIgnored private weak var host: SleepPreventionHost?

    // Held while at least one client is connected: the display stays lit so ScreenCaptureKit does not turn a healthy stream into black frames.
    @ObservationIgnored private var sessionDisplay = PowerAssertion(type: kIOPMAssertionTypeNoDisplaySleep, reason: "Peering session active")
    // Idle sleep only (caffeinate -i): the lid-close switch is the user's own preference.
    @ObservationIgnored private var agentIdle = PowerAssertion(type: kIOPMAssertionTypePreventUserIdleSystemSleep, reason: "Peering is running an agent")
    // PreventSystemSleep (as caffeinate -s) is process-scoped, so it can never leave a Mac unable to sleep. It does not reliably cover a lid close; that is pmset disablesleep, the lid-close switch.
    @ObservationIgnored private var systemSleep = PowerAssertion(type: "PreventSystemSleep", reason: "Peering lid-close sleep prevention")
    @ObservationIgnored private var preferenceDisplay = PowerAssertion(type: kIOPMAssertionTypeNoDisplaySleep, reason: "Peering keep-awake preference")

    private func record(_ message: LocalizedStringResource, level: HostLogEntry.Level = .info) {
        host?.record(message, level: level)
    }

    // MARK: - What the host says

    /// Once, as the app starts. The lid-close check is here and not at a start of hosting, because the Mac it matters on has its window closed after a crash.
    func launch(host: SleepPreventionHost) {
        self.host = host
        dailyWake.attach(log: host)
        lidClose.attach(log: host, schedule: LidCloseSleepSwitch.Schedule(
            switchTouched: { [weak self] in self?.keepAwakeRelease = .notReleased },
            apply: { [weak self] in await self?.applyKeepAwakeSchedule() }
        ))
        Task { await lidClose.adoptSettingAtLaunch() }
        // Started here so a Mac restarted inside its own window does not sit with the schedule off until the pane opens.
        updateKeepAwakeScheduleWatch()
        watchPowerSource()
    }

    /// Starting again takes back the release a stop performed and goes through the schedule, which outside its window holds nothing.
    func hostStarted() {
        Task { await rearmKeepAwake() }
    }

    /// Nothing is hosted, so nobody needs the Mac held up; starting again puts the keep-awake back.
    func hostStopped() {
        Task { await releaseKeepAwake(.hostStopped) }
    }

    func clientConnected() {
        if let result = sessionDisplay.acquire(), result != kIOReturnSuccess {
            hostLog.notice("could not acquire sleep assertion (IOReturn \(result, privacy: .public))")
        }
        wakeDisplayIfAsleep()
        // Somebody is using this Mac: the schedule window is open and a release asked for on the last disconnect is spent. See withholding.
        Task { await rearmKeepAwake() }
    }

    /// The server stays up, so the keep-awake switches get a say that a stop does not give them.
    func lastClientLeft() {
        // The schedule first, then the keep-awake prompt.
        Task { @MainActor in
            await applyKeepAwakeSchedule()
            // Only if something is still held; outside the schedule window the Mac has just been let go.
            if isHolding { scheduleKeepAwakePrompt() }
        }
    }

    /// The undo of the `displaySleepAssertion` session effect.
    func releaseSessionDisplayAssertion() {
        sessionDisplay.release()
    }

    /// The undo of the `sleepDisabledClaim` session effect: quit, where nothing can be awaited.
    func restoreSleepSettingForQuit() {
        lidClose.restoreForQuit()
    }

    func agentActivityChanged(_ active: Bool) {
        guard active else { return agentIdle.release() }
        if let result = agentIdle.acquire(), result != kIOReturnSuccess {
            hostLog.notice("could not acquire the agent sleep assertion (IOReturn \(result, privacy: .public))")
        }
    }

    /// Taking the app off this Mac. Cancelled or failed means nothing else may be removed yet: this is the one step that cannot be redone by running the app again.
    func undoSleepChangesForRemoval() async -> LidCloseSleepControl.Outcome {
        await lidClose.undoForRemoval(cancellingDailyWake: dailyWake.hour != nil)
    }

    // MARK: - The switches

    func setPreventLidCloseSleep(_ on: Bool) {
        Analytics.track(.lidCloseChanged)
        preventLidCloseSleep = on
        UserDefaults.standard.set(on, forKey: Self.preventLidCloseSleepKey)
        keepAwakeRelease = .notReleased
        Task { await applyKeepAwakeSchedule() }
    }

    func setKeepAwakeOnBattery(_ on: Bool) {
        keepAwakeOnBattery = on
        UserDefaults.standard.set(on, forKey: Self.keepAwakeOnBatteryKey)
        Task { await applyKeepAwakeSchedule() }
    }

    func setKeepAwakeSchedule(enabled: Bool) {
        Analytics.track(.keepAwakeScheduleChanged)
        keepAwakeScheduleEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.scheduleEnabledKey)
        keepAwakeRelease = .notReleased
        updateKeepAwakeScheduleWatch()
    }

    func setKeepAwakeHours(start: Int, end: Int) {
        keepAwakeStartHour = start
        keepAwakeEndHour = end
        UserDefaults.standard.set(start, forKey: Self.scheduleStartHourKey)
        UserDefaults.standard.set(end, forKey: Self.scheduleEndHourKey)
        keepAwakeRelease = .notReleased
        Task { await applyKeepAwakeSchedule() }
    }

    /// The user's release, from the prompt or the menu: holds again when a device connects or a switch is touched.
    func releaseKeepAwakeNow() async {
        await releaseKeepAwake(.byUser)
        record("Let this Mac sleep on its own again; the switches are still set as you left them.")
    }

    /// "Keep it awake": the question is answered and nothing changes.
    func dismissReleasePrompt() {
        asksToReleaseKeepAwake = false
    }

    // MARK: - The schedule

    /// Why the switches are on and the Mac is not held; nil while it is, or may be.
    var withholding: KeepAwakeWithholding? {
        KeepAwakeSchedule(isEnabled: keepAwakeScheduleEnabled, startHour: keepAwakeStartHour, endHour: keepAwakeEndHour).withholding(
            hour: Calendar.current.component(.hour, from: Date()),
            clientConnected: host?.hasConnectedClient ?? false,
            release: keepAwakeRelease,
            powerAllowsHolding: KeepAwakePowerPolicy.allowsHolding(powerSource, allowedOnBattery: keepAwakeOnBattery)
        )
    }

    private var isHolding: Bool {
        KeepAwakeHold.isHolding(inForce: withholding == nil, keepsAwake: preventLidCloseSleep, runsWithLidClosed: lidClose.isOn)
    }

    /// The intention stays in the two switches, so the window opening again puts everything back.
    private func applyKeepAwakeSchedule() async {
        let wanted = withholding == nil

        if wanted, preventLidCloseSleep {
            acquireKeepAwakeAssertions()
        } else {
            systemSleep.release()
            preferenceDisplay.release()
        }
        await lidClose.followSchedule(inForce: wanted)
        keepAwakeWithheld = KeepAwakeHold.isWithheld(inForce: wanted, keepsAwake: preventLidCloseSleep, runsWithLidClosed: lidClose.isOn)
    }

    private func acquireKeepAwakeAssertions() {
        if let result = systemSleep.acquire() {
            if result != kIOReturnSuccess {
                hostLog.notice("could not acquire lid sleep assertion (IOReturn \(result, privacy: .public))")
                record("Could not keep the Mac awake (power assertion \(result))", level: .failure)
            } else {
                record("Keep-awake enabled; macOS does not require a permission prompt", level: .info)
            }
        }
        if let result = preferenceDisplay.acquire(), result != kIOReturnSuccess {
            hostLog.notice("could not acquire display sleep assertion (IOReturn \(result, privacy: .public))")
            record("Could not keep the display awake (power assertion \(result))", level: .failure)
        }
    }

    private func updateKeepAwakeScheduleWatch() {
        scheduleTask?.cancel()
        scheduleTask = nil

        guard keepAwakeScheduleEnabled else {
            // Whatever the schedule was holding goes back the moment it stops being in charge.
            Task { await applyKeepAwakeSchedule() }
            return
        }

        scheduleTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.applyKeepAwakeSchedule()
                try? await Task.sleep(for: .seconds(Self.scheduleInterval))
            }
        }
    }

    /// Lets go of everything the keep-awake switches hold; the switches stay where the user put them.
    private func releaseKeepAwake(_ release: KeepAwakeRelease) async {
        asksToReleaseKeepAwake = false
        // Set before applying, so the minute clock that follows reads it and does not put it all straight back.
        keepAwakeRelease = release
        await applyKeepAwakeSchedule()
    }

    private func scheduleKeepAwakePrompt() {
        promptTask?.cancel()
        promptTask = Task { [weak self] in
            try? await Task.sleep(for: Self.promptGrace)
            guard !Task.isCancelled, let self else { return }
            // Everything is re-checked: in two hours somebody may have reconnected, switched off, or the schedule may have let go.
            guard self.host?.hasConnectedClient != true, self.isHolding else { return }
            self.asksToReleaseKeepAwake = true
        }
    }

    private func rearmKeepAwake() async {
        // And the prompt goes with it: nobody is left to ask.
        promptTask?.cancel()
        promptTask = nil
        asksToReleaseKeepAwake = false
        guard keepAwakeRelease.isReleased else { return }
        keepAwakeRelease = .notReleased
        await applyKeepAwakeSchedule()
    }

    // MARK: - Power and the display

    /// A cable pulled out lets the Mac sleep at once, and one plugged in holds it again, with no clock tick to wait for.
    private func watchPowerSource() {
        let monitor = PowerSourceMonitor { [weak self] in
            Task { @MainActor in self?.powerSourceChanged() }
        }
        powerSourceMonitor = monitor
        monitor.start()
    }

    private func powerSourceChanged() {
        powerSource = PowerSourceMonitor.read()
        Task { await applyKeepAwakeSchedule() }
    }

    /// The assertion only keeps a lit display lit; a display slept overnight stays dark when a phone connects.
    private func wakeDisplayIfAsleep() {
        guard CGDisplayIsAsleep(CGMainDisplayID()) != 0 else { return }
        var assertionID: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity("Peering connection" as CFString, kIOPMUserActiveLocal, &assertionID)
        hostLog.notice("display was asleep; declared user activity to wake it")
    }
}
