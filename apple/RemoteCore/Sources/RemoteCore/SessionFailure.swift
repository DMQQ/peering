import Foundation

/// What the session itself found wrong. What its connection reported is ``ClientConnection/Failure``.
public enum SessionFailure: LocalizedError, Sendable {
    case busy
    /// Another phone is using this Mac and the Mac turned this one away. Told apart from a refusal so the app can offer to take over.
    case anotherDeviceConnected
    case protocolMismatch(client: UInt16, host: UInt16)
    case commitmentMismatch
    case noServerKey
    /// The Mac answered and is not the one this device paired with: an impostor, or a Mac reset and paired again.
    case pinMismatch(hostID: String)
    /// Dialled by device ID with nothing in the pin store. Not ``pinMismatch``: there was no key to compare.
    case noPinOnFile(hostID: String)
    /// The Keychain could not be read, so whether a pin exists is unknown. Not ``noPinOnFile``: the user has nothing to pair again.
    case pinsUnreadable
    /// The TLS connection came up and the Mac then said nothing, or stopped partway through the handshake.
    case handshakeTimedOut
    /// The Mac that answered through the relay is not the one whose ID was dialled. A routing check only: authentication is the code comparison.
    case hostIDMismatch(dialled: String, answered: String)
    case unexpected(MessageKind, expected: String)
    case identity(String)

    /// What to say about a network error: for an `NWError`, `localizedDescription` is `Network.NWError error 60`, not a sentence. The table is ``NetworkFailureText``.
    static func describe(_ error: Error) -> String {
        NetworkFailureText.describe(error)
    }

    var reason: ClientSession.FailureReason {
        switch self {
        case .busy: return .busy
        case .anotherDeviceConnected: return .anotherDevice
        case .protocolMismatch: return .protocolMismatch
        case .pinMismatch: return .pinMismatch
        case .noPinOnFile: return .noPinOnFile
        case .pinsUnreadable: return .pinsUnreadable
        case .handshakeTimedOut: return .timedOut
        case .hostIDMismatch: return .hostIDMismatch
        case .identity: return .identity
        case .commitmentMismatch, .noServerKey, .unexpected: return .handshake
        }
    }

    public var errorDescription: String? {
        switch self {
        case .busy:
            return "This session is already connecting or connected."
        case .anotherDeviceConnected:
            return "Another device is already connected to this Mac."
        case .protocolMismatch(let client, let host):
            return "This Mac speaks protocol v\(host) and this app speaks v\(client). Update whichever is older."
        case .commitmentMismatch:
            // Reached only when a peer changed its contribution after seeing ours.
            return "The Mac's pairing reveal did not match its commitment."
        case .noServerKey:
            return "The Mac's certificate did not expose a public key, so it cannot be pinned."
        case .pinMismatch(let hostID):
            // The advice is part of the sentence rather than a second screen: the only way
            // forward is to forget this Mac and pair again. "pinned" is the word
            // ``HostPickerView`` looks for to give this its own title.
            return "Something at this address is not the Mac you paired with (\(hostID)). Its key does not match the key this iPhone pinned for it. If the Mac was reset, forget it here and pair again."
        case .noPinOnFile(let hostID):
            return "This iPhone has no pairing on file for that Mac (\(hostID)). The Mac still trusts this iPhone, so it will not ask to pair again: on the Mac, open Devices and forget this iPhone, then pair again."
        case .handshakeTimedOut:
            return "The Mac connected but did not finish setting up the session. Check that it is awake and try again."
        case .pinsUnreadable:
            return "This iPhone could not read its saved pairings from the Keychain. Unlock the iPhone and try again. Nothing was changed."
        case .hostIDMismatch(let dialled, let answered):
            return "A different Mac answered: \(answered), not \(dialled). Check that the code you scanned or typed came from the Mac you meant."
        case .unexpected(let kind, let expected):
            return "Expected \(expected) from the Mac, got \(kind)."
        case .identity(let detail):
            return "This device's identity could not be loaded: \(detail)"
        }
    }
}
