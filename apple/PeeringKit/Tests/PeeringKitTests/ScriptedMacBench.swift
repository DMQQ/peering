import Foundation
import Network
import RemoteCore
import RemoteCoreTestSupport
import Testing

/// One paired Mac on loopback and what the phone needs to dial it: the seam for testing what the app does with a real wire's events.
struct ScriptedMacBench {
    static let hostID = "paired-mac"

    let mac: ScriptedMac
    private let client: SelfSignedIdentity
    private let pins: ClientPinStore

    static func run(_ body: (ScriptedMacBench) async throws -> Void) async throws {
        let pins = TestPins()
        defer { pins.destroy() }
        try await withTestEnds { client, macIdentity in
            try #require(pins.store.record(hostID: hostID, publicKey: macIdentity.publicKeyBytes), "the pin could not be stored")
            let mac = try ScriptedMac(identity: macIdentity)
            defer { mac.stop() }
            try await body(ScriptedMacBench(mac: mac, client: client, pins: pins.store))
        }
    }

    /// A wire is one dial, as in the app, so each dial takes one of its own.
    func makeWire(onEvent: @escaping @Sendable (ClientSession.Event) -> Void) -> ClientSession {
        ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins, onEvent: onEvent)
    }

    /// Dials the Mac and plays its hello. From then on the Mac's end answers pings and keeps what the phone sends.
    func bringUp(_ wire: ClientSession) async throws -> (link: MacLink, macSide: AnsweringMac) {
        let port = try #require(NWEndpoint.Port(rawValue: mac.port))
        let host = DiscoveredHost(
            id: Self.hostID, name: "Scripted Mac", endpoint: .hostPort(host: "127.0.0.1", port: port),
            protocolVersion: ProtocolInfo.version, interfaceCount: 1
        )
        let attempt = Task { await wire.connect(to: .discovered(host), timeout: 10) }
        let link = try #require(await mac.nextConnection(), "the phone never connected")
        try await greet(link, serverID: Self.hostID, alreadyPaired: true)
        await attempt.value
        try #require(await waitUntil(within: 10) { wire.isReady }, "the session did not reach ready")
        return (link, AnsweringMac(link, answersPings: true))
    }
}
