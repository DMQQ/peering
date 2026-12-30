import Foundation
import RemoteCore

extension SessionModel {
    /// A Keychain that is locked looks like a phone with no pairings, so the user is told once instead of finding every Mac gone.
    func reportUnreadablePins() {
        refreshPinRepairState()
        if pins.takeUnreadableNotice() { pinsUnreadableNoticeShown = true }
        guard !pins.isUnreadable else { return }
        pinsUnreadableNoticeShown = false
        reloadPairedHostIDs()
        eraseMacsLeftBehind()
    }

    /// The only way the trusted list is refreshed: from the pins on file, or in a UI test's seeded state from the seed.
    func reloadPairedHostIDs() {
        #if DEBUG
        if let seeded = PreviewState.requestedAtLaunch?.pairedMacIDs {
            pairedHostIDs = seeded
            return
        }
        #endif
        pairedHostIDs = pins.hostIDs
    }

    func refreshPinRepairState() {
        pinsNeedReset = pins.unreadableState?.canBeReset == true
    }

    /// Deletes pairings that cannot be decoded. The Macs keep their half, so each is paired again from scratch.
    func resetPairedMacs() {
        guard pins.resetCorrupt() else {
            refreshPinRepairState()
            return
        }
        pinsNeedReset = false
        pinsUnreadableNoticeShown = false
        reloadPairedHostIDs()
        eraseMacsLeftBehind()
        publishKnownMacs()
        append(note: String(localized: "Paired Macs were reset. Pair each Mac again."))
    }
}
