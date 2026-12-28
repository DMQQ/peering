import Foundation
import PeeringKit
import RemoteCore

/// This Mac's side of a store of paired phones that cannot be read: counted once, said in the window, and reset when the person asks.
extension HostModel {
    private static let pairedDevicesRereadEvery: Duration = .seconds(5)
    private static let pairedDevicesUnreadableEvent = "host_" + PhoneFailure.Event.pinStoreUnreadable.rawValue

    /// The store raises its alarm on whichever queue found it unreadable, a session's included.
    func watchPairedDevicesStore() {
        PinStoreAlarm.install { [weak self] status in
            Task { @MainActor in self?.pairedDevicesTurnedUnreadable(status: status) }
        }
    }

    private func pairedDevicesTurnedUnreadable(status: Int32?) {
        if pairedDevices.alarmRaised() {
            Analytics.send(Self.pairedDevicesUnreadableEvent, PhoneFailure.pinStoreProperties(status: status))
        }
        rereadPairedDevices()
    }

    /// The one place the window's word on the store is brought up to date.
    func rereadPairedDevices() {
        guard let pins else { return }
        if pairedDevices.storeSays(pins.unreadableState) { pairedClientIDs = pins.peerIDs }
    }

    /// Nothing announces a Keychain that reads again, so the card asks while it is on screen. Ends when the card no longer clears itself or its view goes.
    func rereadPairedDevicesUntilSettled() async {
        while pairedDevices.card?.clearsItself == true {
            do { try await Task.sleep(for: Self.pairedDevicesRereadEvery) } catch { return }
            rereadPairedDevices()
        }
    }

    /// Deletes pairings that cannot be decoded. Each phone keeps its half, so each one pairs again from scratch.
    func resetPairedDevices() {
        guard let pins, pins.resetCorrupt() else {
            record("Could not reset the paired devices", level: .failure)
            rereadPairedDevices()
            return
        }
        // A phone let in on a pin read before the store went bad would otherwise outlive that pin.
        for client in connectedClients { server?.disconnect(clientID: client.id) }
        forgetWhatWasKeptPerPhone()
        rereadPairedDevices()
        record("Paired devices were reset. Pair each iPhone again.")
    }
}
