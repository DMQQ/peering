import CryptoKit
import Foundation
import Security
import Testing

@testable import SSHCore

/// The bytes, entries and attributes installed builds already hold. A change that fails one of these strands every server key, password and passcode saved with a shipped build. Blobs are written by hand: a round trip through this build's encoder says nothing about another build's.
@Suite("The SSH stores read what the shipped build wrote and write what that build reads")
struct SSHSecretShippedFormatTests {
    private static let hostID = UUID(uuidString: "8E1F2C4A-5B6D-4E7F-8091-A2B3C4D5E6F7") ?? UUID()
    private static let endpoint = SSHEndpoint(hostname: "Box.local", port: 22)
    private static let hostKey = Data([0x01, 0x02, 0x03])
    private static let firstSeen = Date(timeIntervalSinceReferenceDate: 700_000_000)

    private static let knownHostsBlob = Data(#"{"box.local:22":{"hostname":"box.local","port":22,"algorithm":"ssh-ed25519","publicKey":"AQID","firstSeen":700000000}}"#.utf8)
    private static let passwordBlob = Data(#"{"8E1F2C4A-5B6D-4E7F-8091-A2B3C4D5E6F7":{"password":{"_0":"hunter2"}}}"#.utf8)
    private static let keyBlob = Data(#"{"8E1F2C4A-5B6D-4E7F-8091-A2B3C4D5E6F7":{"key":{"_0":{"privateKey":"PRIVATE","publicKey":"ssh-ed25519 AAAA label","passphrase":"correct horse"}}}}"#.utf8)
    /// Salt bytes 0 to 15 and the SHA-256 of those bytes followed by the digits 481620.
    private static let passcodeBlob = Data(#"{"8E1F2C4A-5B6D-4E7F-8091-A2B3C4D5E6F7":{"salt":"AAECAwQFBgcICQoLDA0ODw==","hash":"pb6lxzLRPcQUvH7qQHFsfwLP4L0cAWXDOsyDNDYi+z4="}}"#.utf8)

    private func backend(holding blob: Data, service: String, account: String) -> InMemorySecretBackend {
        let backend = InMemorySecretBackend()
        backend.write(blob, service: service, account: account)
        return backend
    }

    /// An object's key order is not fixed, so written bytes are held to their JSON value.
    private func json(_ backend: InMemorySecretBackend, service: String, account: String) throws -> NSDictionary {
        let data = try #require(backend.stored(service: service, account: account))
        let object = try JSONSerialization.jsonObject(with: data)
        return try #require(object as? NSDictionary)
    }

    // MARK: Known hosts

    @Test func aHostKeyAShippedBuildPinnedStillMatchesAndStillCatchesAChange() {
        let hosts = SSHKnownHosts(backend: backend(holding: Self.knownHostsBlob, service: "pl.dmq.peering.ssh.knownhosts", account: "known-hosts"))
        let known = KnownHost(hostname: "box.local", port: 22, algorithm: "ssh-ed25519", publicKey: Self.hostKey, firstSeen: Self.firstSeen)

        #expect(hosts.decision(for: Self.endpoint, publicKey: Self.hostKey) == .match(known))
        #expect(hosts.decision(for: Self.endpoint, publicKey: Data([0x09])) == .changed(known))
    }

    @Test func aPinnedHostKeyIsWrittenAsTheShippedBuildWroteIt() throws {
        let backend = InMemorySecretBackend()
        #expect(SSHKnownHosts(backend: backend).record(endpoint: Self.endpoint, algorithm: "ssh-ed25519", publicKey: Self.hostKey, now: Self.firstSeen))

        let entry: [String: Any] = ["hostname": "box.local", "port": 22, "algorithm": "ssh-ed25519", "publicKey": "AQID", "firstSeen": 700_000_000]
        let expected = ["box.local:22": entry] as NSDictionary
        #expect(try json(backend, service: "pl.dmq.peering.ssh.knownhosts", account: "known-hosts") == expected)
        let shipped = try JSONSerialization.jsonObject(with: Self.knownHostsBlob) as? NSDictionary
        #expect(shipped == expected)
    }

    // MARK: Credentials

    @Test func aPasswordAndAKeyAShippedBuildSavedStillReadBack() {
        let passwords = SSHCredentialStore(backend: backend(holding: Self.passwordBlob, service: "pl.dmq.peering.ssh.credentials", account: "credentials"))
        #expect(passwords.credential(for: Self.hostID) == .password("hunter2"))

        let keys = SSHCredentialStore(backend: backend(holding: Self.keyBlob, service: "pl.dmq.peering.ssh.credentials", account: "credentials"))
        guard case .key(let pair) = keys.credential(for: Self.hostID) else {
            Issue.record("a key saved by a shipped build must read back as a key")
            return
        }
        #expect(pair.privateKey == "PRIVATE")
        #expect(pair.publicKey == "ssh-ed25519 AAAA label")
        #expect(pair.passphrase == "correct horse")
    }

    @Test func aPasswordIsWrittenByteForByteAsTheShippedBuildWroteIt() {
        let backend = InMemorySecretBackend()
        #expect(SSHCredentialStore(backend: backend).save(.password("hunter2"), for: Self.hostID))
        #expect(backend.stored(service: "pl.dmq.peering.ssh.credentials", account: "credentials") == Self.passwordBlob)
    }

    @Test func aKeyIsWrittenAsTheShippedBuildWroteItAndAKeyWithNoPassphraseLeavesTheFieldOut() throws {
        // The memberwise initializer is private, so the pairs come from the fields a shipped build stored.
        let fields = ["privateKey": "PRIVATE", "publicKey": "ssh-ed25519 AAAA label"]
        let withPassphrase = fields.merging(["passphrase": "correct horse"]) { _, new in new }
        let backend = InMemorySecretBackend()
        let store = SSHCredentialStore(backend: backend)

        let pair = try JSONDecoder().decode(SSHKeyPair.self, from: JSONSerialization.data(withJSONObject: withPassphrase))
        #expect(store.save(.key(pair), for: Self.hostID))
        let shipped = try JSONSerialization.jsonObject(with: Self.keyBlob) as? NSDictionary
        #expect(try json(backend, service: "pl.dmq.peering.ssh.credentials", account: "credentials") == shipped)

        let plain = try JSONDecoder().decode(SSHKeyPair.self, from: JSONSerialization.data(withJSONObject: fields))
        #expect(store.save(.key(plain), for: Self.hostID))
        let expected = [Self.hostID.uuidString: ["key": ["_0": fields]]] as NSDictionary
        #expect(try json(backend, service: "pl.dmq.peering.ssh.credentials", account: "credentials") == expected)
    }

    // MARK: Passcodes

    @Test func aPasscodeAShippedBuildSetStillOpensItsServerAndNoOther() {
        let store = SSHPasscodeStore(backend: backend(holding: Self.passcodeBlob, service: "pl.dmq.peering.ssh.passcodes", account: "passcodes"))
        #expect(store.presence(for: Self.hostID) == .stored)
        #expect(store.verify("481620", for: Self.hostID))
        #expect(store.verify("481621", for: Self.hostID) == false)
    }

    @Test func aPasscodeIsWrittenAsASixteenByteSaltAndTheDigestTheShippedBuildChecks() throws {
        let backend = InMemorySecretBackend()
        #expect(SSHPasscodeStore(backend: backend).set("481620", for: Self.hostID))

        let entries = try json(backend, service: "pl.dmq.peering.ssh.passcodes", account: "passcodes")
        let entry = try #require(entries[Self.hostID.uuidString] as? [String: String])
        #expect(entries.count == 1)
        #expect(entry.count == 2)
        let salt = try #require(Data(base64Encoded: entry["salt"] ?? ""))
        let hash = try #require(Data(base64Encoded: entry["hash"] ?? ""))
        #expect(salt.count == 16)
        #expect(hash == Data(SHA256.hash(data: salt + Data("481620".utf8))))
    }

    // MARK: Keychain entries

    @Test func eachStoreKeepsItsEntryWhereEveryShippedBuildLooks() {
        #expect(SSHKnownHosts.service == "pl.dmq.peering.ssh.knownhosts")
        #expect(SSHKnownHosts.account == "known-hosts")
        #expect(SSHCredentialStore.service == "pl.dmq.peering.ssh.credentials")
        #expect(SSHCredentialStore.account == "credentials")
        #expect(SSHPasscodeStore.service == "pl.dmq.peering.ssh.passcodes")
        #expect(SSHPasscodeStore.account == "passcodes")
    }

    @Test func anEntryIsAGenericPasswordNamedByServiceAndAccountAndNothingElse() {
        let item = KeychainSecretBackend.item(service: "pl.dmq.peering.ssh.credentials", account: "credentials")
        #expect(item.count == 3)
        #expect(item[kSecClass as String] as? String == kSecClassGenericPassword as String)
        #expect(item[kSecAttrService as String] as? String == "pl.dmq.peering.ssh.credentials")
        #expect(item[kSecAttrAccount as String] as? String == "credentials")
    }

    /// The shipped build states the accessibility on an update as well as an insert.
    @Test func anEntryNeverLeavesTheDeviceAndSaysSoOnEveryWrite() {
        let bytes = Data("entry".utf8)
        let attributes = KeychainSecretBackend.attributes(bytes)
        #expect(attributes.count == 2)
        #expect(attributes[kSecValueData as String] as? Data == bytes)
        #expect(attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }
}
