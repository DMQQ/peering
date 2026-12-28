import Foundation
import PeeringKit
import Observation
import RemoteCore
import SSHCore

extension SSHModel {
    /// Called from the transport, so it hops to the main actor to queue a sheet and waits. `owner` is the tab that asked: closing it answers its prompts with no.
    func ask(about prompt: SSHHostKeyPrompt, owner: UUID) async -> Bool {
        await withCheckedContinuation { continuation in
            Task { @MainActor in
                guard terminals.contains(where: { $0.id == owner }) else {
                    continuation.resume(returning: false)
                    return
                }
                keyQueue.enqueue(PendingKeyPrompt(prompt: SSHKeyPrompt(prompt: prompt), continuation: continuation), owner: owner)
                keyPrompt = keyQueue.current?.prompt
            }
        }
    }

    func answerKeyPrompt(_ accepted: Bool) {
        keyQueue.removeCurrent()?.continuation.resume(returning: accepted)
        keyPrompt = keyQueue.current?.prompt
    }

    func refuseKeyPrompts() {
        for pending in keyQueue.removeAll() { pending.continuation.resume(returning: false) }
        keyPrompt = nil
    }

    func refuseKeyPrompts(ownedBy owner: UUID) {
        for pending in keyQueue.removeAll(owner: owner) { pending.continuation.resume(returning: false) }
        keyPrompt = keyQueue.current?.prompt
    }

    static func describe(_ error: SSHSessionError) -> String {
        switch error {
        case .hostKeyRejected:
            return String(localized: "You did not accept this server's key.")
        case .hostKeyChanged:
            return String(localized: "The server's key has changed since you last connected. If this was not you, do not continue.")
        case .hostKeysUnreadable:
            return String(localized: "The saved server keys could not be read, so this server's key could not be checked. Nothing was sent.")
        case .transport(let reason):
            return reason
        case .connectFailed(let kind, let reason):
            return describe(kind) ?? reason
        case .notConnected:
            return String(localized: "The connection ended.")
        // A browse that failed is reported where it happened (see `browseMessage(_:)`).
        case .browse(let reason):
            return reason
        // Nor is a forward that failed: its sentence belongs on the forward's row. This case only keeps the switch exhaustive as the error type grows.
        case .forward(let reason):
            return HostWireText.localized(SSHForwarder.describe(reason))
        }
    }

    /// Nil where the error's own text is all there is to say.
    private static func describe(_ kind: SSHFailureKind) -> String? {
        switch kind {
        case .nameNotFound:
            return String(localized: "No server by that name could be found. Check the host name, and whether this iPhone needs a VPN to see it.")
        case .refused:
            return String(localized: "The server answered, but nothing accepts SSH on that port. Check the port, and that the SSH service is on (Remote Login, on a Mac).")
        case .unreachable:
            return String(localized: "There is no route to the server from this network. If it is on a private network, join it or its VPN first.")
        case .timedOut:
            return String(localized: "The server did not answer. It may be off or asleep, or a firewall may be dropping the connection.")
        case .signInRejected:
            return String(localized: "The server turned down the sign-in. Check the user name, and the password or that the key is in the server's authorized_keys.")
        case .hostKeyChanged, .hostKeyRejected, .other:
            return nil
        }
    }
}
