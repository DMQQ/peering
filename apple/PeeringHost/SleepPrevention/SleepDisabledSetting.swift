import Foundation
import Observation
import PeeringKit
import RemoteCore
import os

private let hostLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

/// `pmset disablesleep` as this Mac has it: the reading, the administrator rule that makes the command silent, and the claim that this app turned it on.
/// The only code that runs the change, so the claim always moves with the machine.
@MainActor
@Observable
final class SleepDisabledSetting {
    enum Route: Sendable {
        /// Through the sudoers rule, with no prompt.
        case silent
        /// Through the system's authentication dialog.
        case askingForAdmin(prompt: String)
    }

    /// Four outcomes, one more than LidCloseSleepControl.Outcome: alreadyThere means the Mac is where it was asked and no command was run, so the claim on the setting stays whatever it was.
    enum Application {
        case applied
        case alreadyThere
        case cancelled
        case failed(String)
    }

    /// The last reading. Kept apart from what was asked: they diverge after a crash, a force quit or an outside pmset.
    private(set) var state: LidCloseSleep.SleepDisabledState?

    /// nil when unasked or when sudo will not list, which the row treats as not knowing rather than not installed.
    private(set) var ruleInstalled: Bool?

    /// The last change asked for, which the next one waits behind. See change(_:by:).
    @ObservationIgnored private var lastChange: Task<LidCloseSleepControl.Outcome, Never>?

    private let claim = HostDefaults.standard.sleepDisabledClaim

    var isClaimed: Bool { claim.isHeld }

    /// The setting was found off, or turned off by a root script: nothing is left to own.
    func dropClaim() { claim.drop() }

    /// Whether a path nobody asked for (the schedule, the battery floor) may make this change.
    func allowsUnasked(disabling: Bool) -> Bool {
        SleepDisabledClaim.allowsUnasked(disabling: disabling, isHeld: claim.isHeld)
    }

    @discardableResult
    func readState() async -> LidCloseSleep.SleepDisabledState {
        let reading = await LidCloseSleepControl.sleepDisabledState()
        state = reading
        return reading
    }

    /// Asked of sudo rather than the disk, and re-asked whenever the pane opens, to catch a hand-removed rule.
    func checkRule() async {
        guard let grants = await LidCloseSleepControl.ruleGrants() else {
            ruleInstalled = nil
            return
        }
        ruleInstalled = grants.coversBoth
    }

    /// One at a time: the switch, the schedule and the launch repair all come here, and two commands interleaved could leave the claim describing the earlier one.
    func change(_ disabled: Bool, by route: Route = .silent) async -> LidCloseSleepControl.Outcome {
        let earlier = lastChange
        let change = Task { () -> LidCloseSleepControl.Outcome in
            _ = await earlier?.value
            let claim = self.claim
            let heldBefore = claim.begin(disabling: disabled)
            let outcome: LidCloseSleepControl.Outcome
            switch route {
            case .silent:
                outcome = await LidCloseSleepControl.setSleepDisabled(disabled)
            case .askingForAdmin(let prompt):
                outcome = await LidCloseSleepControl.setSleepDisabledAskingForAdmin(disabled, prompt: prompt)
            }
            claim.finish(disabling: disabled, succeeded: outcome == .done, heldBefore: heldBefore)
            return outcome
        }
        lastChange = change
        return await change.value
    }

    /// A password is asked only if the silent route has nothing to offer, which matters when turning the switch off with the rule gone: a Mac with sleep disabled cannot otherwise be put back.
    /// alreadyThere is read before the prompt and is never a success: no command of this app's put the setting there now.
    func apply(_ wanted: Bool) async -> Application {
        let target: LidCloseSleep.SleepDisabledState = wanted ? .on : .off

        // Read before writing: sudo -n pmset -a disablesleep 1 exits 0 whether it flipped the setting or found it flipped, and claiming another tool's setting would make quit turn it off.
        // Kept, because the schedule compares against this reading and would otherwise turn on, and so claim, a setting it believes is off.
        if await readState() == target { return .alreadyThere }

        let outcome = await change(wanted)
        if case .cancelled = outcome { return .cancelled }

        if case .failed(let message) = outcome {
            // Re-read, not believed: this is where the rule was just deleted by hand and turning the switch off is the only way to undo a Mac that stopped sleeping.
            await checkRule()
            guard ruleInstalled != true else { return .failed(message) }
            return Self.application(of: await change(
                wanted,
                by: .askingForAdmin(prompt: wanted
                    ? String(localized: "Peering will stop this Mac sleeping with the lid closed.")
                    : String(localized: "Peering will let this Mac sleep normally again."))
            ))
        }

        return .applied
    }

    private static func application(of outcome: LidCloseSleepControl.Outcome) -> Application {
        switch outcome {
        case .done: return .applied
        case .cancelled: return .cancelled
        case .failed(let message): return .failed(message)
        }
    }

    /// One prompt undoes the setting too: both halves run as root in one script, in that order, because the rule is what lets this app turn the setting off later.
    func removeRule() async -> LidCloseSleepControl.Outcome {
        let outcome = await LidCloseSleepControl.removeRule()
        if outcome == .done {
            ruleInstalled = false
            claim.drop()
        }
        return outcome
    }

    /// Everything root owns, in one prompt, for taking the app off this Mac.
    func undoEverything(cancellingDailyWake: Bool) async -> LidCloseSleepControl.Outcome {
        let outcome = await LidCloseSleepControl.undoSleepChanges(cancellingDailyWake: cancellingDailyWake)
        if outcome == .done { claim.drop() }
        return outcome
    }

    /// Quit, where nothing can be awaited. A failure leaves the claim in place on purpose: the next launch is the next chance to undo it.
    /// - Parameter changesDrained: false when a change begun before the quit is still running and can turn the setting on after this.
    func restoreIfOursForQuit(changesDrained: Bool) {
        guard claim.isHeld else { return }
        let outcome = LidCloseSleepControl.restoreSleepSilently()
        let givenUp = QuitSleepRestore.givesUpClaim(restored: outcome == .done, changesDrained: changesDrained)
        claim.finish(disabling: false, succeeded: givenUp, heldBefore: true)
        if case .failed(let message) = outcome {
            // The unified log, not the host's list: the window is closing and an entry in a list nobody will read is not a diagnostic.
            hostLog.notice("could not restore lid-close sleep on quit: \(message, privacy: .public)")
        }
    }
}
