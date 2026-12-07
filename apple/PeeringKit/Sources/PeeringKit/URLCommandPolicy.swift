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
    /// Any page can open these links, so a Mac link always asks, and a connect asks when a session is already live.
    public static func decide(
        _ command: URLCommand,
        isLocked: Bool,
        hasLiveSession: Bool,
        hasLiveShells: Bool
    ) -> Decision {
        if isLocked { return .holdUntilUnlock }
        switch command {
        case .disconnect: return hasLiveSession ? .confirm : .run
        case .endShells: return hasLiveShells ? .confirm : .run
        case .connect, .unlock, .wake: return hasLiveSession ? .confirm : .run
        case .openHost: return .confirm
        case .chat, .pairingCode: return .run
        }
    }
}
