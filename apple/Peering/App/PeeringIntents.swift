import AppIntents
import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI

/// Intents open the app: a session is an identity and sockets owned by this process.
/// The model is handed over once at launch. Weak: an intent must never be the thing keeping a session alive.
@MainActor
enum IntentHost {
    static weak var model: SessionModel?

    static weak var servers: SSHModel?

    /// The same door as a `peering://` link, so an intent waits behind the app lock and names only a paired Mac.
    static weak var commands: URLCommandRouter?
}

/// Protocol-required statics here are `let`: Swift 6 reads a stored `static var` as shared mutable state.
struct MacEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Mac")
    static let defaultQuery = MacQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct MacQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [MacEntity] {
        SharedStore.knownMacs
            .filter { identifiers.contains($0.id) }
            .map { MacEntity(id: $0.id, name: $0.name) }
    }

    func suggestedEntities() async throws -> [MacEntity] {
        SharedStore.knownMacs.map { MacEntity(id: $0.id, name: $0.name) }
    }

    func defaultResult() async -> MacEntity? {
        SharedStore.knownMacs.first.map { MacEntity(id: $0.id, name: $0.name) }
    }
}

struct ServerEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Server")
    static let defaultQuery = ServerQuery()

    let id: String
    let name: String
    let detail: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(detail)")
    }
}

struct ServerQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [ServerEntity] {
        SharedStore.knownServers
            .filter { identifiers.contains($0.id) }
            .map { ServerEntity(id: $0.id, name: $0.name, detail: $0.detail) }
    }

    func suggestedEntities() async throws -> [ServerEntity] {
        SharedStore.knownServers.map { ServerEntity(id: $0.id, name: $0.name, detail: $0.detail) }
    }

    func defaultResult() async -> ServerEntity? {
        SharedStore.knownServers.first.map {
            ServerEntity(id: $0.id, name: $0.name, detail: $0.detail)
        }
    }
}

struct ConnectToMacIntent: AppIntent {
    static let title: LocalizedStringResource = "Connect to a Mac"
    static let description = IntentDescription(
        "Opens Peering and connects to one of the Macs you have paired with."
    )
    static let openAppWhenRun = true

    @Parameter(title: "Mac")
    var mac: MacEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run { Analytics.featureUsed(.intentRun) }
        guard let model = IntentHost.model, let servers = IntentHost.servers, let commands = IntentHost.commands else {
            return .result(dialog: "Peering is not ready yet. Try again in a moment.")
        }
        // The list comes from the widgets' store, which can still name a Mac unpaired since.
        if let mac, !model.pairedHostIDs.contains(mac.id) {
            return .result(dialog: "\(mac.name) is no longer paired with this iPhone.")
        }
        commands.handle(.connect(hostID: mac?.id), model: model, servers: servers)
        if let mac {
            return .result(dialog: "Connecting to \(mac.name).")
        }
        return .result(dialog: "Connecting to your Mac.")
    }
}

struct DisconnectIntent: AppIntent {
    static let title: LocalizedStringResource = "Disconnect"
    static let description = IntentDescription("Ends the current Peering session.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run { Analytics.featureUsed(.intentRun) }
        // Any Mac, not the one on screen: the phrase is what a user says to mean stop everything.
        guard let model = IntentHost.model, model.hasOpenSession else {
            return .result(dialog: "Not connected.")
        }
        model.disconnect()
        return .result(dialog: "Disconnected.")
    }
}

struct OpenShellIntent: AppIntent {
    static let title: LocalizedStringResource = "Open a shell"
    static let description = IntentDescription(
        "Opens Peering and starts an SSH shell on one of your saved servers."
    )
    static let openAppWhenRun = true

    @Parameter(title: "Server")
    var server: ServerEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run { Analytics.featureUsed(.intentRun) }
        guard let model = IntentHost.servers else {
            return .result(dialog: "Peering is not ready yet. Try again in a moment.")
        }

        let host: SSHHost?
        if let server {
            host = model.hosts.first { $0.id.uuidString == server.id }
        } else {
            host = model.hosts.first
        }

        guard let host else {
            return .result(dialog: "You have not saved any servers yet.")
        }

        model.openShellFromIntent(host)
        return .result(
            dialog: model.hasStoredCredential(for: host)
                ? "Opening a shell on \(host.displayName)."
                : "Opening \(host.displayName). Peering needs your password."
        )
    }
}

struct EndShellsIntent: AppIntent {
    static let title: LocalizedStringResource = "End my shells"
    static let description = IntentDescription("Ends every SSH shell Peering has open.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run { Analytics.featureUsed(.intentRun) }
        guard let model = IntentHost.servers, !model.openShells.isEmpty else {
            return .result(dialog: "No shells are open.")
        }
        let count = model.openShells.count
        model.closeAllShells()
        return .result(dialog: count == 1 ? "Ended your shell." : "Ended \(count) shells.")
    }
}

/// Every phrase must contain `\(.applicationName)`, or the build rejects it.

struct PeeringShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ConnectToMacIntent(),
            phrases: [
                // Not "to my Mac": the App Store refuses any Siri phrase containing "mac"
                // (error 90626), in every language, and the phrase cannot ship without it.
                "Connect \(.applicationName) to my computer",
                "Connect \(.applicationName)",
            ],
            shortTitle: "Connect to a Mac",
            systemImageName: "display"
        )

        AppShortcut(
            intent: DisconnectIntent(),
            phrases: [
                "Disconnect \(.applicationName)",
                "Stop \(.applicationName)",
            ],
            shortTitle: "Disconnect",
            systemImageName: "xmark.circle"
        )

        AppShortcut(
            intent: OpenShellIntent(),
            phrases: [
                "Open a shell on \(\.$server) in \(.applicationName)",
                "Open a shell in \(.applicationName)",
                "Connect to a server in \(.applicationName)",
            ],
            shortTitle: "Open a shell",
            systemImageName: "terminal"
        )

        AppShortcut(
            intent: EndShellsIntent(),
            phrases: [
                "End my shells in \(.applicationName)",
                "Close my shells in \(.applicationName)",
            ],
            shortTitle: "End my shells",
            systemImageName: "xmark.circle"
        )
    }
}
