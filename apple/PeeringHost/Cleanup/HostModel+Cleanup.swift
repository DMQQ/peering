import AppKit
import RemoteCore

extension HostModel {
    enum CleanupOutcome {
        /// The administrator prompt was dismissed, so nothing was changed.
        case cancelled
        case failed(String)
        /// The app is on its way out. Steps that failed on the way are listed for the person to finish by hand.
        case finished(warnings: [String])
    }

    /// Takes Peering off this Mac: sleep back to normal, hooks and login item removed, phones unpaired, permissions reset, then the app trashed and quit. The administrator step goes first and stops everything if it is declined, since it is the only one that cannot be undone by running the app again.
    func cleanUpAndRemove() async -> CleanupOutcome {
        let bundleID = Bundle.main.bundleIdentifier ?? "pl.dmq.peering.host"
        var warnings: [String] = []

        if lidCloseRuleInstalled == true || keepRunningWithLidClosed || wakeScheduleHour != nil {
            switch await LidCloseSleepControl.undoSleepChanges(cancellingDailyWake: wakeScheduleHour != nil) {
            case .cancelled: return .cancelled
            case .failed(let message): return .failed(message)
            case .done: break
            }
        } else {
            LidCloseSleepControl.restoreSleepSilently()
        }

        do {
            try TerminalHookInstaller.uninstall()
        } catch {
            warnings.append(String(localized: "Could not remove the Claude Code hooks (\(error.localizedDescription))."))
        }
        do {
            try LaunchAtLogin.set(false)
        } catch {
            warnings.append(error.localizedDescription)
        }
        unpairAll()

        let reset = LidCloseSleepControl.run("/usr/bin/tccutil", HostCleanup.permissionResetArguments(bundleID: bundleID))
        if reset.status != 0 {
            warnings.append(String(localized: "Could not reset the permissions. Remove Peering from Accessibility and Screen Recording in System Settings."))
        }

        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        let leftovers = HostCleanup.leftovers(bundleID: bundleID, library: library)
        scheduleAfterQuit(HostCleanup.afterQuitScript(bundleID: bundleID, leftovers: leftovers), warnings: &warnings)
        await trashApp(warnings: &warnings)
        NSApp.terminate(nil)
        return .finished(warnings: warnings)
    }

    /// A child shell outlives this process, which is the point: it deletes what the app writes as it quits.
    private func scheduleAfterQuit(_ script: String, warnings: inout [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]
        do {
            try process.run()
        } catch {
            warnings.append(String(localized: "Could not schedule the removal of Peering's files (\(error.localizedDescription))."))
        }
    }

    private func trashApp(warnings: inout [String]) async {
        do {
            _ = try await NSWorkspace.shared.recycle([Bundle.main.bundleURL])
        } catch {
            warnings.append(String(localized: "Could not move Peering to the Trash (\(error.localizedDescription))."))
        }
    }
}
