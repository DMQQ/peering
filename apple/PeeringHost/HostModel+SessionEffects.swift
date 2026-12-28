import Foundation
import PeeringKit
import RemoteCore

/// Taking back what was turned on for the phones. Which effects, for which ending and in what order is ``SessionEffects``'s answer; this is only how each one is undone.
extension HostModel {
    /// An undo that could not finish leaves its effect on, so the next ending tries it again.
    func undoSessionEffects(for reason: SessionEffects.EndReason) {
        // First, and whatever is listed: a phone's key can be down before the main actor has heard of its connect.
        if reason.endsInput { endInput() }
        for effect in sessionEffects.toUndo(for: reason) where undo(effect) {
            sessionEffects.turnedOff(effect)
        }
    }

    /// Returns whether the effect is off now. No default on purpose: a new effect does not compile until it says here how it is undone.
    private func undo(_ effect: SessionEffect) -> Bool {
        switch effect {
        case .routineScheduler:
            server?.routineScheduler.stop()
        case .agentProcesses:
            // Not through each chat's stop(): that signals after a grace a process on its way out will not live to see.
            AgentProcess.terminateAllForQuit()
        case .agentIdleSleepAssertion:
            sleepPrevention.agentActivityChanged(false)
        case .terminalShells:
            server?.terminalManager.terminateAllForQuit()
        case .sleepDisabledClaim:
            sleepPrevention.restoreSleepSettingForQuit()
        case .connections:
            server?.closeConnectionsForQuit()
        case .largerText:
            largerText.restoreForTermination()
            return largerText.heldDisplay == nil
        case .screenWatch:
            stopScreenWatch()
        case .inputWatchers:
            textFocusWatcher.stop()
            frontmostAppWatcher.stop()
            pointerWatcher.stop()
            // The pointer's last report after a joystick, set with the watchers and aimed at the server of the phone that connected.
            input.lock.withLock { input.onJoystickSettled = nil }
        case .sourceThumbnails:
            coordinator?.watchSourceThumbnails(false)
        case .heldInput:
            // A client that dies mid-chord takes its key-up with it, and deinit does not run at exit.
            releaseInputLeftHeld()
        case .displaySleepAssertion:
            sleepPrevention.releaseSessionDisplayAssertion()
        case .privacyMode:
            return privacyMode.endForSession()
        case .captureSourceCount:
            lastCountedCaptureSource = nil
        case .virtualDisplays:
            return virtualDisplays.removeDisplaysMadeForPhones()
        }
        return true
    }
}

extension HostModel: SleepPreventionHost, VirtualDisplayHost, PrivacyModeHost {
    var hasConnectedClient: Bool { !connectedClients.isEmpty }

    func displayWillBeMadeForPhone() {
        sessionEffects.turnOn([.virtualDisplays])
    }

    func privacyModeWillTurnOn() {
        sessionEffects.turnOn([.privacyMode])
    }

    func tellPhones(_ notice: NoticePayload) {
        server?.broadcastNotice(notice)
    }
}
