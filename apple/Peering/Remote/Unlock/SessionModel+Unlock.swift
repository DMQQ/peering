import PeeringKit
import RemoteCore
import os

private let unlockLog = Logger(subsystem: "pl.dmq.peering", category: "unlock")

extension SessionModel {
    /// The `peering://unlock` route: brings that Mac up, and its sheet appears once it reports the lock screen.
    func requestUnlock(hostID: String) {
        guard pairedHostIDs.contains(hostID) else { return }
        let coordinator = MacUnlockCoordinator.shared
        coordinator.request(hostID: hostID)
        if let session = sessions.first(where: { $0.hostID == hostID && $0.phase == .ready }) {
            activateSession(session.id)
            coordinator.observe(session.remoteNotice, hostID: hostID)
        } else {
            openMac(hostID: hostID)
        }
    }

    /// While the lock screen is up the unlock sheet is the way in, so nothing opens the keyboard on its own: the focused password field did, a moment before the sheet.
    var isMacLocked: Bool {
        MacUnlockGate.isLocked(remoteNotice) || MacUnlockCoordinator.shared.presentedHostID != nil
    }

    func hasMacPassword(hostID: String) -> Bool {
        MacPasswordStore().hasPassword(hostID: hostID)
    }

    func forgetMacPassword(hostID: String) {
        do {
            try MacPasswordStore().forget(hostID: hostID)
        } catch {
            unlockLog.error("the saved Mac password could not be deleted: \(String(describing: error), privacy: .public)")
        }
    }

    /// Wakes the lock screen, then types the password and Return through the same input path as the keyboard.
    func typeMacPassword(_ password: String, lockedDisplayID: UInt32?) async {
        releaseLatchedModifiers()
        if let lockedDisplayID, activeSourceID != CaptureSource.display(lockedDisplayID).stableID {
            showLockScreen(on: lockedDisplayID)
            showKeyboard = false
        }
        for command in MacUnlockKeystrokes.wake { send(command) }
        // A sleeping display takes a moment to light and focus the password field; keys sent sooner are lost.
        do {
            try await Task.sleep(for: .milliseconds(700))
        } catch {
            return
        }
        sendPasswordKeystrokes(password)
    }

    /// A password window already has the focus and the Mac is awake, so the keys go straight in: no wake, no waiting, no change of what the picture shows.
    func typeAuthorizationPassword(_ password: String) {
        releaseLatchedModifiers()
        sendPasswordKeystrokes(password)
    }

    private func sendPasswordKeystrokes(_ password: String) {
        let commands = MacUnlockKeystrokes.typing(password) { character in
            KeycodeMap.macOSKeycode(forCharacter: character).map { ($0, KeycodeMap.characterNeedsShift(character)) }
        }
        for command in commands { send(command) }
    }
}
