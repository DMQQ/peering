import Foundation
import Security
import Testing

@testable import RemoteCore

/// The bytes, items and attributes installed builds already hold. A change that fails one of these strands every pairing made with a shipped build.
@Suite("A pin store reads what the shipped build wrote and writes what that build reads")
struct PinStoreShippedFormatTests {
    private static let peerID = "8E1F2C4A-5B6D-4E7F-8091-A2B3C4D5E6F7"
    /// A P-256 point whose base64 has both a slash and a plus: the shipped encoder writes the slash escaped.
    private static let key = Data([0x04] + [UInt8](0xbf...0xfe))
    private static let otherKey = Data([0x04] + [UInt8](repeating: 0xab, count: 64))
    private static let onePin = Data(#"{"8E1F2C4A-5B6D-4E7F-8091-A2B3C4D5E6F7":"BL\/AwcLDxMXGx8jJysvMzc7P0NHS09TV1tfY2drb3N3e3+Dh4uPk5ebn6Onq6+zt7u\/w8fLz9PX29\/j5+vv8\/f4="}"#.utf8)
    private static let twoPins = Data(#"{"8E1F2C4A-5B6D-4E7F-8091-A2B3C4D5E6F7":"BL\/AwcLDxMXGx8jJysvMzc7P0NHS09TV1tfY2drb3N3e3+Dh4uPk5ebn6Onq6+zt7u\/w8fLz9PX29\/j5+vv8\/f4=","mac-studio":"BKurq6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6s="}"#.utf8)

    /// What the shipped store did with an item's bytes.
    private func shippedDecode(_ data: Data?) throws -> [String: Data] {
        try JSONDecoder().decode([String: Data].self, from: try #require(data))
    }

    @Test func theMacReadsThePhonesAShippedHostStored() {
        let store = PinStore(backing: InMemoryPinBacking(primary: Self.twoPins))
        #expect(store.peerIDs == [Self.peerID, "mac-studio"])
        #expect(store.lookup(Self.peerID) == .pinned(Self.key))
        #expect(store.check("mac-studio", presenting: Self.otherKey) == .matches)
    }

    @Test func thePhoneReadsTheMacsAShippedPhoneStored() {
        let store = ClientPinStore(backing: InMemoryPinBacking(primary: Self.twoPins))
        #expect(store.hostIDs == [Self.peerID, "mac-studio"])
        #expect(store.pin(for: Self.peerID) == Self.key)
        #expect(store.pin(for: "mac-studio") == Self.otherKey)
    }

    @Test func aBackupAShippedBuildStoredRestoresTheMacsPins() {
        let store = PinStore(backing: InMemoryPinBacking(backup: Self.onePin))
        #expect(store.lookup(Self.peerID) == .pinned(Self.key))
    }

    @Test func onePinIsWrittenByteForByteAsTheShippedBuildWroteItInBothItems() {
        let host = InMemoryPinBacking()
        #expect(PinStore(backing: host).record(peerID: Self.peerID, publicKey: Self.key))
        #expect(host.stored(.primary) == Self.onePin)
        #expect(host.stored(.backup) == Self.onePin)

        let phone = InMemoryPinBacking()
        #expect(ClientPinStore(backing: phone).record(hostID: Self.peerID, publicKey: Self.key))
        #expect(phone.stored(.primary) == Self.onePin)
        #expect(phone.stored(.backup) == Self.onePin)
    }

    /// A dictionary's key order is not fixed, so two pins are held to what the shipped reader makes of them.
    @Test func aPinAddedToShippedBytesIsReadByTheShippedBuild() throws {
        let items = InMemoryPinBacking(primary: Self.onePin, backup: Self.onePin)
        #expect(PinStore(backing: items).record(peerID: "mac-studio", publicKey: Self.otherKey))

        let expected = [Self.peerID: Self.key, "mac-studio": Self.otherKey]
        #expect(try shippedDecode(items.stored(.primary)) == expected)
        #expect(try shippedDecode(items.stored(.backup)) == expected)
        #expect(try shippedDecode(Self.twoPins) == expected)
    }

    @Test func forgettingEveryPeerLeavesTheEmptyDictionaryTheShippedBuildLeft() {
        let items = InMemoryPinBacking(primary: Self.onePin, backup: Self.onePin)
        #expect(PinStore(backing: items).removeAll())
        #expect(items.stored(.primary) == Data("{}".utf8))
        #expect(items.stored(.backup) == Data("{}".utf8))
    }

    private func isGenericPassword(_ item: [String: Any], service: String, account: String) -> Bool {
        item.count == 3
            && item[kSecClass as String] as? String == kSecClassGenericPassword as String
            && item[kSecAttrService as String] as? String == service
            && item[kSecAttrAccount as String] as? String == account
    }

    @Test func theMacKeepsItsPhonesInTheItemsEveryShippedHostUses() {
        let items = KeychainPinBacking.hostStandard
        #expect(isGenericPassword(items.item(.primary), service: "pl.dmq.peering.pins", account: "paired-clients"))
        #expect(isGenericPassword(items.item(.backup), service: "pl.dmq.peering.pins", account: "paired-clients-backup"))
    }

    @Test func thePhoneKeepsItsMacsInTheItemsEveryShippedPhoneUses() {
        let items = KeychainPinBacking.phoneStandard
        #expect(isGenericPassword(items.item(.primary), service: "pl.dmq.peering.client.pins", account: "paired-hosts"))
        #expect(isGenericPassword(items.item(.backup), service: "pl.dmq.peering.client.pins", account: "paired-hosts.backup"))
    }

    /// The shipped host states the accessibility on every write, so an item made before the rule gains it.
    @Test func theMacsItemsNeverLeaveTheDeviceAndSayOnEveryWrite() {
        let items = KeychainPinBacking.hostStandard
        let deviceOnly = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String
        let bytes = Data("pins".utf8)

        let insert = items.insertAttributes(bytes, into: .backup)
        #expect(insert.count == 5)
        #expect(isGenericPassword(insert.filter { $0.key != kSecValueData as String && $0.key != kSecAttrAccessible as String }, service: "pl.dmq.peering.pins", account: "paired-clients-backup"))
        #expect(insert[kSecValueData as String] as? Data == bytes)
        #expect(insert[kSecAttrAccessible as String] as? String == deviceOnly)

        let update = items.updateAttributes(bytes)
        #expect(update.count == 2)
        #expect(update[kSecValueData as String] as? Data == bytes)
        #expect(update[kSecAttrAccessible as String] as? String == deviceOnly)
    }

    /// The shipped phone states the accessibility only when it adds the item. These tests run on a Mac, where its client build used the plain after-first-unlock class; on iOS it is the device-only one.
    @Test func thePhonesItemsStateTheirAccessibilityOnlyWhenAdded() {
        let items = KeychainPinBacking.phoneStandard
        let bytes = Data("pins".utf8)

        let insert = items.insertAttributes(bytes, into: .primary)
        #expect(insert.count == 5)
        #expect(insert[kSecValueData as String] as? Data == bytes)
        #if os(iOS)
        #expect(insert[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        #else
        #expect(insert[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlock as String)
        #endif

        let update = items.updateAttributes(bytes)
        #expect(update.count == 1)
        #expect(update[kSecValueData as String] as? Data == bytes)
    }
}
