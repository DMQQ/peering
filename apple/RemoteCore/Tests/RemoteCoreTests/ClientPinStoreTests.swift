import Foundation
import Security
import Testing
@testable import RemoteCore

@Suite struct ClientPinStoreTests {
    private let key = Data([1, 2, 3])
    private let other = Data([4, 5, 6])

    @Test func anEmptyKeychainIsNotUnreadable() {
        let store = ClientPinStore(backing: InMemoryPinBacking())
        #expect(!store.isUnreadable)
        #expect(store.isEmpty)
    }

    @Test func aLockedKeychainIsUnreadableNotEmpty() {
        let keychain = InMemoryPinBacking()
        keychain.lockKeychain()
        let store = ClientPinStore(backing: keychain)
        #expect(store.isUnreadable)
        #expect(store.pin(for: "mac") == nil)
    }

    @Test func recordingWhileUnreadableIsRefusedAndWritesNothing() {
        let keychain = InMemoryPinBacking()
        #expect(ClientPinStore(backing: keychain).record(hostID: "old", publicKey: key))

        keychain.lockKeychain()
        let store = ClientPinStore(backing: keychain)
        #expect(store.record(hostID: "new", publicKey: other) == false)

        keychain.unlockKeychain()
        #expect(ClientPinStore(backing: keychain).hostIDs == ["old"])
    }

    @Test func aStoreThatBecameReadableKeepsTheEarlierPinsWhenRecording() {
        let keychain = InMemoryPinBacking()
        _ = ClientPinStore(backing: keychain).record(hostID: "old", publicKey: key)

        keychain.lockKeychain()
        let store = ClientPinStore(backing: keychain)
        keychain.unlockKeychain()

        #expect(store.record(hostID: "new", publicKey: other))
        #expect(store.hostIDs == ["new", "old"])
    }

    @Test func aWriteReReadsSoAnotherWritersPinSurvives() {
        let keychain = InMemoryPinBacking()
        let first = ClientPinStore(backing: keychain)
        let second = ClientPinStore(backing: keychain)
        #expect(first.record(hostID: "a", publicKey: key))
        #expect(second.record(hostID: "b", publicKey: other))
        #expect(ClientPinStore(backing: keychain).hostIDs == ["a", "b"])
    }

    @Test func aLockedKeychainThatOpensLaterIsReadAgainOnLookup() {
        let keychain = InMemoryPinBacking()
        _ = ClientPinStore(backing: keychain).record(hostID: "mac", publicKey: key)
        keychain.lockKeychain()
        let store = ClientPinStore(backing: keychain)
        #expect(store.pin(for: "mac") == nil)
        keychain.unlockKeychain()
        #expect(store.pin(for: "mac") == key)
        #expect(!store.isUnreadable)
    }

    @Test func aCorruptPrimaryIsRestoredFromTheBackup() {
        let keychain = InMemoryPinBacking()
        _ = ClientPinStore(backing: keychain).record(hostID: "mac", publicKey: key)
        keychain.store(Data("not json".utf8), in: .primary)
        #expect(ClientPinStore(backing: keychain).pin(for: "mac") == key)
    }

    @Test func aMissingPrimaryIsRestoredFromTheBackup() {
        let keychain = InMemoryPinBacking()
        _ = ClientPinStore(backing: keychain).record(hostID: "mac", publicKey: key)
        keychain.store(nil, in: .primary)
        #expect(ClientPinStore(backing: keychain).pin(for: "mac") == key)
    }

    @Test func aFailedWriteLeavesThePinsAsTheyWere() {
        let keychain = InMemoryPinBacking()
        let store = ClientPinStore(backing: keychain)
        _ = store.record(hostID: "old", publicKey: key)
        keychain.refuseWrites()
        #expect(store.record(hostID: "new", publicKey: other) == false)
        #expect(store.hostIDs == ["old"])
    }

    @Test func theUnreadableNoticeComesOnceAndOnlyWhileUnreadable() {
        let keychain = InMemoryPinBacking()
        keychain.lockKeychain()
        let store = ClientPinStore(backing: keychain)
        #expect(store.takeUnreadableNotice())
        #expect(!store.takeUnreadableNotice())

        #expect(!ClientPinStore(backing: InMemoryPinBacking()).takeUnreadableNotice())
    }

    @Test func aCorruptPrimaryWithNoBackupIsUnreadableAndNeverOverwritten() {
        let keychain = InMemoryPinBacking()
        _ = ClientPinStore(backing: keychain).record(hostID: "mac", publicKey: key)
        keychain.store(Data("not json".utf8), in: .primary)
        keychain.store(nil, in: .backup)
        let raised = Raised()
        let alarm = PinStoreAlarm()
        alarm.install { raised.add($0) }
        let store = ClientPinStore(backing: keychain, alarm: alarm)
        #expect(store.isUnreadable)
        #expect(raised.all == [nil])
        #expect(store.record(hostID: "new", publicKey: other) == false)
        #expect(keychain.stored(.primary) == Data("not json".utf8))
    }

    @Test func aCorruptBackupWithNoPrimaryIsUnreadableToo() {
        let keychain = InMemoryPinBacking()
        _ = ClientPinStore(backing: keychain).record(hostID: "mac", publicKey: key)
        keychain.store(nil, in: .primary)
        keychain.store(Data("not json".utf8), in: .backup)
        #expect(ClientPinStore(backing: keychain, alarm: PinStoreAlarm()).isUnreadable)
    }

    @Test func anAlarmRaisedBeforeAnyHandlerExistsIsDeliveredOnInstall() {
        let keychain = InMemoryPinBacking()
        keychain.lockKeychain()
        let alarm = PinStoreAlarm()
        _ = ClientPinStore(backing: keychain, alarm: alarm)
        let raised = Raised()
        alarm.install { raised.add($0) }
        #expect(raised.all == [errSecInteractionNotAllowed])
        alarm.install { raised.add($0) }
        #expect(raised.all.count == 1)
    }

    @Test func aStoreThatStaysUnreadableRaisesItsAlarmOnce() {
        let keychain = InMemoryPinBacking()
        let alarm = PinStoreAlarm()
        let raised = Raised()
        alarm.install { raised.add($0) }
        let store = ClientPinStore(backing: keychain, alarm: alarm)

        keychain.lockKeychain()
        #expect(!store.record(hostID: "mac", publicKey: key))
        #expect(!store.record(hostID: "other", publicKey: other))
        #expect(store.isUnreadable)

        #expect(raised.all == [errSecInteractionNotAllowed])
    }

    @Test func aHandlerThatReEntersTheStoreIsRunOutsideTheLock() {
        let keychain = InMemoryPinBacking()
        let alarm = PinStoreAlarm()
        let store = ClientPinStore(backing: keychain, alarm: alarm)
        let seen = Raised()
        alarm.install { _ in seen.add(store.isUnreadable ? 1 : 0) }
        keychain.lockKeychain()
        #expect(store.record(hostID: "new", publicKey: other) == false)
        #expect(seen.all == [1])
    }

    @Test func aCorruptPrimaryWithNoBackupIsCorruptAndCanBeReset() {
        let keychain = InMemoryPinBacking()
        keychain.store(Data("not json".utf8), in: .primary)
        let store = ClientPinStore(backing: keychain)
        #expect(store.unreadableState == .corrupt)
        #expect(store.unreadableState?.canBeReset == true)
    }

    @Test func aLockedKeychainIsUnavailableAndCannotBeReset() {
        let keychain = InMemoryPinBacking()
        keychain.lockKeychain()
        let store = ClientPinStore(backing: keychain)
        #expect(store.unreadableState == .keychainUnavailable)
        #expect(store.unreadableState?.canBeReset == false)
        #expect(!store.resetCorrupt())
    }

    @Test func aReadableStoreHasNoUnreadableState() {
        let store = ClientPinStore(backing: InMemoryPinBacking())
        #expect(store.unreadableState == nil)
    }

    @Test func resettingACorruptStoreDeletesBothItemsAndAllowsPairingAgain() {
        let keychain = InMemoryPinBacking()
        _ = ClientPinStore(backing: keychain).record(hostID: "old", publicKey: key)
        keychain.store(Data("not json".utf8), in: .primary)
        keychain.store(Data("not json".utf8), in: .backup)
        let store = ClientPinStore(backing: keychain)
        #expect(store.record(hostID: "new", publicKey: other) == false)

        #expect(store.resetCorrupt())

        #expect(store.unreadableState == nil)
        #expect(store.isEmpty)
        #expect(keychain.stored(.primary) == nil)
        #expect(store.record(hostID: "new", publicKey: other))
        #expect(ClientPinStore(backing: keychain).hostIDs == ["new"])
    }

    @Test func resetRefusesAReadableStoreSoNoGoodPinIsErased() {
        let keychain = InMemoryPinBacking()
        let store = ClientPinStore(backing: keychain)
        _ = store.record(hostID: "mac", publicKey: key)

        #expect(!store.resetCorrupt())
        #expect(store.hostIDs == ["mac"])
    }

    @Test func resetFailsAndStaysCorruptWhenTheItemsCannotBeDeleted() {
        let keychain = InMemoryPinBacking()
        keychain.store(Data("not json".utf8), in: .primary)
        let store = ClientPinStore(backing: keychain)
        keychain.refuseDeletes()

        #expect(!store.resetCorrupt())
        #expect(store.unreadableState == .corrupt)
    }
}

private final class Raised: @unchecked Sendable {
    private let lock = NSLock()
    private var statuses: [Int32?] = []
    func add(_ status: Int32?) { lock.withLock { statuses.append(status) } }
    var all: [Int32?] { lock.withLock { statuses } }
}
