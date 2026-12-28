import Foundation
import PeeringKit
import RemoteCore

/// The sentence for a failure in the user's language. RemoteCore's own sentences are English and are for the log; a failure with no cause keeps the sentence it came with.
enum FailureText {
    static func message(for cause: ClientSession.FailureCause) -> String {
        switch cause {
        case .sessionBusy:
            return String(localized: "Peering is already connecting to this Mac. Give it a moment, then try again.")
        case .anotherDeviceConnected:
            return String(localized: "Another phone is using this Mac. Wait for it to finish, or take over if it is yours.")
        case .handshakeTimedOut:
            return String(localized: "The Mac connected but did not finish setting up the session. Check that it is awake and try again.")
        case .handshakeUnreadable:
            return String(localized: "The Mac sent something this app could not read. Update Peering on both devices and try again.")
        case .pinsUnreadable:
            return String(localized: "This iPhone could not read its saved pairings from the Keychain. Unlock the iPhone and try again. Nothing was changed.")
        case .pairingNotSaved:
            return String(localized: "The pairing succeeded but this device could not save it. Check that the Keychain is available.")
        case .connectTimedOut:
            return String(localized: "The Mac did not answer in time. Check that it is awake and that Peering is open on it, then try again.")
        case .hostClosed:
            return String(localized: "The Mac closed the connection.")
        case .hostUnresponsive:
            return String(localized: "The Mac stopped answering. It may have moved networks, or the connection was interrupted.")
        case .videoLost:
            return String(localized: "The picture stopped and did not come back. Try connecting again.")
        case .pictureNeverStarted:
            return String(localized: "The Mac is connected but is not sending its screen. Try again in a moment, or restart Peering on the Mac.")
        case .relayTimedOut:
            return String(localized: "Relay did not answer in time. Check this device's internet connection, then try again.")
        case .relayHostOffline:
            return String(localized: "This Mac is not online. Check that it is awake, that Peering is open on it, and that it is connected to the internet.")
        case .lanAddressNotFound:
            return String(localized: "Peering could not find this Mac on this network. Check that it is awake and on the same Wi-Fi as this device, then try again.")
        case .relayUnavailable:
            return String(localized: "The relay answered in a way this app could not use. Try again in a moment.")
        case .network(let kind):
            return message(for: kind)
        case .protocolMismatch, .relayVersionMismatch:
            return versionMessage(cause.versionGap)
        case .identityChanged(let hostID):
            return String(localized: "This Mac's identity has changed. What answered at this address (\(hostID)) does not have the key this iPhone saved when it paired. Only continue if you expect this, for example because the Mac was reset or Peering was reinstalled on it. If you do, forget this Mac here and pair again. If you do not, do not connect.")
        case .noPinOnFile(let hostID):
            return String(localized: "This iPhone has no pairing on file for that Mac (\(hostID)). The Mac still trusts this iPhone, so it will not ask to pair again: on the Mac, open Devices and forget this iPhone, then pair again.")
        case .hostIDMismatch(let dialled, let answered):
            return String(localized: "A different Mac answered: \(answered), not \(dialled). Check that the code you scanned or typed came from the Mac you meant.")
        case .relayRefused(let message):
            return String(localized: "The relay refused the session: \(message)")
        case .hostRefused(let message):
            return String(localized: "The Mac refused the session: \(HostWireText.localized(message))")
        }
    }

    /// The phase the app keeps: the failure sentence worded for the user when it has a cause, otherwise untouched.
    static func localized(_ phase: ClientSession.Phase, cause: ClientSession.FailureCause?, platform: HostPlatform = .mac) -> ClientSession.Phase {
        guard case .failed = phase, let cause else { return phase }
        return .failed(platform.adapt(message(for: cause)))
    }

    static func identityMessage(for error: Error) -> String {
        if let failure = error as? SelfSignedIdentity.Failure, failure.isKeychainRefusal {
            return String(localized: "The Keychain would not give up this device's key. Unlock the iPhone and reopen Peering.")
        }
        return String(localized: "This device's key could not be created or read.")
    }

    /// One sentence for a version mismatch whichever end noticed it, naming the side to update when the numbers say which.
    private static func versionMessage(_ gap: ClientSession.FailureCause.VersionGap?) -> String {
        switch gap {
        case .appIsOlder:
            return String(localized: "This app is older than Peering on the Mac. Update Peering from the App Store, then connect again.")
        case .macIsOlder:
            return String(localized: "Peering on the Mac is older than this app. Update Peering on the Mac, then connect again.")
        case .unknown, nil:
            return String(localized: "The Mac and this app are running different versions of Peering. Update both, then connect again.")
        }
    }

    private static func message(for kind: NetworkFailureText.Kind) -> String {
        switch kind {
        case .connectionReset:
            return String(localized: "The Mac closed the connection. It may have quit, restarted, or gone to sleep.")
        case .connectionRefused:
            return String(localized: "The Mac refused the connection. Check that Peering is running on it.")
        case .notAnswering:
            return String(localized: "The Mac did not answer. Check that it is awake and that Peering is open on it.")
        case .unreachable:
            return String(localized: "The Mac could not be reached on this network.")
        case .connectionLost:
            return String(localized: "The connection to the Mac was lost.")
        case .noNetwork:
            return String(localized: "This device is not on a network.")
        case .cannotOpen:
            return String(localized: "This device could not open the connection it needs.")
        case .interrupted:
            return String(localized: "The connection to the Mac was interrupted.")
        case .hostDown:
            return String(localized: "The Mac is switched off or asleep.")
        case .failed:
            return String(localized: "The connection to the Mac failed.")
        }
    }
}
