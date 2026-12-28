import Foundation
import RemoteCore

public struct TestSetupError: Error, CustomStringConvertible {
    public let description: String
    public init(_ description: String) { self.description = description }
}

/// The probe key carries its own tag and is destroyed at once, so it neither reads nor mints the app identity.
public let keychainIsUsable: Bool = {
    let tag = Data("pl.dmq.peering.tests.keychain-probe.\(UUID().uuidString)".utf8)
    defer { try? SelfSignedIdentity.destroy(role: .client, keyTag: tag) }
    let identity = try? SelfSignedIdentity.loadOrCreate(
        role: .client,
        commonName: "Keychain probe",
        keyTag: tag
    )
    return identity != nil
}()

/// **The tag is the whole point.** `loadOrCreate` defaults to a fixed tag belonging to the real
/// app, so a test that let it default would load the developer's own key and the teardown here
/// would then delete it. A fresh tag per identity keeps the two apart in both directions, which is
/// a mistake this project has already made once from a probe, in the other direction.
public func withIdentity<T>(
    role: SelfSignedIdentity.Role,
    commonName: String,
    _ body: (SelfSignedIdentity) async throws -> T
) async throws -> T {
    let tag = Data("pl.dmq.peering.tests.identity.\(UUID().uuidString)".utf8)
    let identity = try SelfSignedIdentity.loadOrCreate(role: role, commonName: commonName, keyTag: tag)
    defer { try? SelfSignedIdentity.destroy(role: role, keyTag: tag) }
    return try await body(identity)
}

public func withTestEnds<T>(
    _ body: (_ client: SelfSignedIdentity, _ mac: SelfSignedIdentity) async throws -> T
) async throws -> T {
    try await withIdentity(role: .client, commonName: "Test iPhone") { client in
        try await withIdentity(role: .server, commonName: "Scripted Mac") { mac in
            try await body(client, mac)
        }
    }
}
