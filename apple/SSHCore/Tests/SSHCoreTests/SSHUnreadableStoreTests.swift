import Foundation
import Security
import Testing

@testable import SSHCore

/// The two ways an entry can be there and not readable. The backend keeps accepting writes in both, so a store that wrote anyway is caught by the bytes changing.
enum UnreadableCause: String, CaseIterable, Sendable {
    case keychainRefuses
    case bytesDoNotDecode

    func apply(to backend: InMemorySecretBackend, service: String, account: String) {
        switch self {
        case .keychainRefuses:
            backend.refuseReads(with: errSecInteractionNotAllowed)
        case .bytesDoNotDecode:
            backend.write(Data("not the dictionary this build wrote".utf8), service: service, account: account)
        }
    }
}

@Suite("Known hosts that cannot be read are not an empty store")
struct SSHKnownHostsUnreadableTests {
    private static let endpoint = SSHEndpoint(hostname: "box.local", port: 22)
    private static let other = SSHEndpoint(hostname: "db.local", port: 22)
    private static let keyA = Data([0x01, 0x02, 0x03])
    private static let keyB = Data([0x09, 0x08, 0x07])

    private let backend = InMemorySecretBackend()
    private var hosts: SSHKnownHosts { SSHKnownHosts(backend: backend) }
    private var stored: Data? { backend.stored(service: SSHKnownHosts.service, account: SSHKnownHosts.account) }

    private func pinBothThenBreak(_ cause: UnreadableCause) -> Data? {
        hosts.record(endpoint: Self.endpoint, algorithm: "ssh-ed25519", publicKey: Self.keyA)
        hosts.record(endpoint: Self.other, algorithm: "ssh-ed25519", publicKey: Self.keyA)
        cause.apply(to: backend, service: SSHKnownHosts.service, account: SSHKnownHosts.account)
        return stored
    }

    @Test("a pinned host is not taken for one never seen", arguments: UnreadableCause.allCases)
    func aPinnedHostIsNotUnknown(_ cause: UnreadableCause) {
        _ = pinBothThenBreak(cause)
        #expect(hosts.decision(for: Self.endpoint, publicKey: Self.keyA) == .unreadable)
        #expect(hosts.decision(for: Self.endpoint, publicKey: Self.keyB) == .unreadable)
    }

    @Test("recording a key is refused and the stored bytes stay", arguments: UnreadableCause.allCases)
    func recordingIsRefused(_ cause: UnreadableCause) {
        let before = pinBothThenBreak(cause)
        #expect(hosts.record(endpoint: Self.endpoint, algorithm: "ssh-ed25519", publicKey: Self.keyB) == false)
        #expect(stored == before)
    }

    @Test("forgetting a host is refused and the stored bytes stay", arguments: UnreadableCause.allCases)
    func forgettingIsRefused(_ cause: UnreadableCause) {
        let before = pinBothThenBreak(cause)
        #expect(hosts.forget(Self.endpoint) == false)
        #expect(stored == before)
    }

    @Test("once the Keychain answers again every pin is where it was")
    func pinsSurviveAnUnreadableSpell() {
        _ = pinBothThenBreak(.keychainRefuses)
        hosts.record(endpoint: Self.endpoint, algorithm: "ssh-ed25519", publicKey: Self.keyB)
        backend.allowReads()

        #expect(hosts.host(for: Self.other)?.publicKey == Self.keyA)
        guard case .changed(let known) = hosts.decision(for: Self.endpoint, publicKey: Self.keyB) else {
            Issue.record("the key pinned before the spell must still be the one on file")
            return
        }
        #expect(known.publicKey == Self.keyA)
    }
}

@Suite("Credentials that cannot be read are not an empty store")
struct SSHCredentialStoreUnreadableTests {
    private let backend = InMemorySecretBackend()
    private var store: SSHCredentialStore { SSHCredentialStore(backend: backend) }
    private var stored: Data? { backend.stored(service: SSHCredentialStore.service, account: SSHCredentialStore.account) }

    private func saveTwoThenBreak(_ cause: UnreadableCause) -> (first: UUID, second: UUID, before: Data?) {
        let first = UUID()
        let second = UUID()
        store.save(.password("one"), for: first)
        store.save(.password("two"), for: second)
        cause.apply(to: backend, service: SSHCredentialStore.service, account: SSHCredentialStore.account)
        return (first, second, stored)
    }

    @Test("a save is refused and the stored bytes stay", arguments: UnreadableCause.allCases)
    func savingIsRefused(_ cause: UnreadableCause) {
        let saved = saveTwoThenBreak(cause)
        #expect(store.save(.password("typed again"), for: saved.first) == false)
        #expect(store.save(.password("new host"), for: UUID()) == false)
        #expect(stored == saved.before)
    }

    @Test("a removal is refused, since the credential may still be there", arguments: UnreadableCause.allCases)
    func removingIsRefused(_ cause: UnreadableCause) {
        let saved = saveTwoThenBreak(cause)
        #expect(store.remove(for: saved.first) == false)
        #expect(stored == saved.before)
    }

    @Test("once the Keychain answers again every credential is where it was")
    func credentialsSurviveAnUnreadableSpell() {
        let saved = saveTwoThenBreak(.keychainRefuses)
        store.save(.password("typed again"), for: saved.first)
        backend.allowReads()

        #expect(store.credential(for: saved.first) == .password("one"))
        #expect(store.credential(for: saved.second) == .password("two"))
    }
}

@Suite("Passcodes that cannot be read are not an empty store")
struct SSHPasscodeStoreUnreadableTests {
    private let backend = InMemorySecretBackend()
    private var store: SSHPasscodeStore { SSHPasscodeStore(backend: backend) }
    private var stored: Data? { backend.stored(service: SSHPasscodeStore.service, account: SSHPasscodeStore.account) }

    private func setTwoThenBreak(_ cause: UnreadableCause) -> (first: UUID, second: UUID, before: Data?) {
        let first = UUID()
        let second = UUID()
        store.set("111111", for: first)
        store.set("222222", for: second)
        cause.apply(to: backend, service: SSHPasscodeStore.service, account: SSHPasscodeStore.account)
        return (first, second, stored)
    }

    @Test("a server's passcode is neither stored nor absent, and nothing opens its lock", arguments: UnreadableCause.allCases)
    func presenceIsUnreadable(_ cause: UnreadableCause) {
        let set = setTwoThenBreak(cause)
        #expect(store.presence(for: set.first) == .unreadable)
        #expect(store.presence(for: UUID()) == .unreadable)
        #expect(store.verify("111111", for: set.first) == false)
    }

    @Test("a readable store says which servers have a passcode")
    func presenceWhenReadable() {
        let host = UUID()
        #expect(store.presence(for: host) == .absent)
        store.set("111111", for: host)
        #expect(store.presence(for: host) == .stored)
        #expect(store.presence(for: UUID()) == .absent)
    }

    @Test("setting a passcode is refused and the stored bytes stay", arguments: UnreadableCause.allCases)
    func settingIsRefused(_ cause: UnreadableCause) {
        let set = setTwoThenBreak(cause)
        #expect(store.set("333333", for: UUID()) == false)
        #expect(stored == set.before)
    }

    @Test("a removal is refused, since the passcode may still be there", arguments: UnreadableCause.allCases)
    func removingIsRefused(_ cause: UnreadableCause) {
        let set = setTwoThenBreak(cause)
        #expect(store.remove(for: set.first) == false)
        #expect(stored == set.before)
    }

    @Test("once the Keychain answers again every passcode opens its own server")
    func passcodesSurviveAnUnreadableSpell() {
        let set = setTwoThenBreak(.keychainRefuses)
        store.set("333333", for: UUID())
        backend.allowReads()

        #expect(store.verify("111111", for: set.first))
        #expect(store.verify("222222", for: set.second))
    }
}
