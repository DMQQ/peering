import Foundation
import RemoteCore

/// What a `peering://` link asks for. Any page or app can open one, so what runs is decided here and not at the call site.
public enum URLCommand: Equatable, Sendable {
    case connect(hostID: String?)
    /// A Mac's QR code or shared link: connects when the Mac is paired, starts pairing otherwise.
    case openHost(hostID: String)
    case chat(chatID: UUID, hostID: String?)
    case pairingCode(URL)
    case disconnect
    case endShells
    /// Opens a paired Mac and offers the Unlock sheet once it reports its lock screen.
    case unlock(hostID: String)
    /// Sends a paired Mac a wake packet, then connects to it.
    case wake(hostID: String)
    /// Opened by the share extension once it has staged files: the app shows where on the Mac they go.
    case receiveShared

    /// The Mac a command is about, when it names one.
    public var hostID: String? {
        switch self {
        case .connect(let hostID): hostID
        case .openHost(let hostID), .unlock(let hostID), .wake(let hostID): hostID
        case .chat(_, let hostID): hostID
        case .pairingCode, .disconnect, .endShells, .receiveShared: nil
        }
    }
}

public enum URLCommandPolicy {
    public enum Decision: Equatable, Sendable {
        case run
        /// Ends something the user may not want ended, so a person is asked first.
        case confirm
        /// The app lock is up: kept, and run once it opens.
        case holdUntilUnlock
    }

    public static func parse(_ url: URL) -> URLCommand? {
        guard url.scheme == "peering" else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        func value(_ name: String) -> String? { items?.first { $0.name == name }?.value }

        switch url.host {
        case "connect":
            return .connect(hostID: value("id"))
        case "chat":
            guard let chatID = value("id").flatMap(UUID.init(uuidString:)) else { return nil }
            return .chat(chatID: chatID, hostID: value("host").flatMap { $0.isEmpty ? nil : $0 })
        case PairingPayload.codeHost:
            return .pairingCode(url)
        case "send":
            return .receiveShared
        case "disconnect":
            return .disconnect
        case "end-shells":
            return .endShells
        case "unlock":
            guard let hostID = value("host"), !hostID.isEmpty else { return nil }
            return .unlock(hostID: hostID)
        case "wake":
            guard let hostID = value("host"), !hostID.isEmpty else { return nil }
            return .wake(hostID: hostID)
        default:
            return nil
        }
    }

    /// Nothing runs behind the lock. Ending a session or shells asks only when there is something to end.
    /// A link to a Mac asks only when it would pull the phone off another Mac that is live: connecting to a paired Mac costs nothing, and pairing a new one still needs the six digits compared on the Mac. A Mac already open is just shown.
    public static func decide(
        _ command: URLCommand,
        isLocked: Bool,
        hasLiveSession: Bool,
        hasLiveShells: Bool,
        targetIsOpen: Bool = false
    ) -> Decision {
        if isLocked { return .holdUntilUnlock }
        switch command {
        case .disconnect: return hasLiveSession ? .confirm : .run
        case .endShells: return hasLiveShells ? .confirm : .run
        case .connect, .openHost, .unlock, .wake: return hasLiveSession && !targetIsOpen ? .confirm : .run
        case .chat, .pairingCode, .receiveShared: return .run
        }
    }
}
