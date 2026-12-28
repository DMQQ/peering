import Foundation
import Testing

@testable import RemoteCore

@Suite("The pin store")
struct PinStoreTests {
    private let mac = Data([0x04] + Array(repeating: 0xab, count: 64))
    private let phone = Data([0x04] + Array(repeating: 0xcd, count: 64))

    @Test func aRecordedPinSurvivesTheStoreThatRecordedIt() {
        let storage = InMemoryPinBacking()

        let first = PinStore(backing: storage)
        #expect(first.record(peerID: "mac-1", publicKey: mac))

        let second = PinStore(backing: storage)
        #expect(second.peerIDs == ["mac-1"])
        #expect(second.pin(for: "mac-1") == mac)
        #expect(second.contains(publicKey: mac))
        #expect(!second.contains(publicKey: phone))
    }

    /// A write that did not land must not be remembered as though it had.
    @Test func aWriteThatFailsIsNotRemembered() {
        let storage = InMemoryPinBacking()
        storage.refuseWrites()
        let store = PinStore(backing: storage)

        #expect(!store.record(peerID: "mac-1", publicKey: mac))
        #expect(store.peerIDs.isEmpty)
        #expect(store.pin(for: "mac-1") == nil)
    }

    @Test func aFailedRepairKeepsTheKeyThatWasAlreadyThere() {
        let storage = InMemoryPinBacking()
        let store = PinStore(backing: storage)
        #expect(store.record(peerID: "mac-1", publicKey: mac))

        storage.refuseWrites()
        #expect(!store.record(peerID: "mac-1", publicKey: phone))

        #expect(store.pin(for: "mac-1") == mac)
        #expect(store.contains(publicKey: mac))
        #expect(!store.contains(publicKey: phone))
    }

    /// A failed removal leaves the peer pinned, the safe direction.
    @Test func aFailedRemovalKeepsThePin() {
        let storage = InMemoryPinBacking()
        let store = PinStore(backing: storage)
        #expect(store.record(peerID: "mac-1", publicKey: mac))

        storage.refuseWrites()
        #expect(!store.remove(peerID: "mac-1"))
        #expect(store.pin(for: "mac-1") == mac)

        storage.acceptWrites()
        #expect(store.remove(peerID: "mac-1"))
        #expect(store.peerIDs.isEmpty)
    }

    @Test func aFailedRemoveAllKeepsEveryPinInMemoryAndInStorage() {
        let storage = InMemoryPinBacking()
        let store = PinStore(backing: storage)
        #expect(store.record(peerID: "mac-1", publicKey: mac))
        #expect(store.record(peerID: "phone-1", publicKey: phone))

        storage.refuseWrites()
        #expect(!store.removeAll())
        #expect(store.pin(for: "mac-1") == mac)
        #expect(store.pin(for: "phone-1") == phone)

        storage.acceptWrites()
        #expect(store.removeAll())
        #expect(store.peerIDs.isEmpty)
    }

    @Test func bytesThatDoNotDecodeAreUnreadableAndNeverOverwritten() {
        let garbage = Data("not json at all".utf8)
        let storage = InMemoryPinBacking(primary: garbage)
        let store = PinStore(backing: storage, alarm: PinStoreAlarm())

        #expect(store.unreadableState == .corrupt)
        #expect(store.lookup("mac-1") == .unreadable)
        #expect(!store.record(peerID: "mac-2", publicKey: phone))
        #expect(!store.remove(peerID: "mac-1"))
        #expect(storage.stored(.primary) == garbage)
        #expect(storage.stored(.backup) == nil)
    }

    @Test func aBackupThatDoesNotDecodeIsUnreadableWhenThePrimaryIsGone() {
        let garbage = Data("garbage".utf8)
        let storage = InMemoryPinBacking(backup: garbage)
        let store = PinStore(backing: storage, alarm: PinStoreAlarm())

        #expect(store.unreadableState == .corrupt)
        #expect(!store.record(peerID: "phone-a", publicKey: phone))
        #expect(storage.stored(.primary) == nil)
        #expect(storage.stored(.backup) == garbage)
    }

    /// The backup can be a write behind: answering from it could trust a phone the primary has since dropped.
    @Test func aPrimaryThatCannotBeReadIsNotAnsweredFromTheBackup() {
        let storage = InMemoryPinBacking()
        #expect(PinStore(backing: storage).record(peerID: "phone-a", publicKey: phone))
        storage.lockKeychain([.primary])

        let store = PinStore(backing: storage, alarm: PinStoreAlarm())
        #expect(store.unreadableState == .keychainUnavailable)
        #expect(store.lookup("phone-a") == .unreadable)
        #expect(!store.contains(publicKey: phone))
        #expect(store.peerIDs.isEmpty)
    }

    @Test func aPeerIsPinnedOrNotOnlyWhileTheStoreCanBeRead() {
        let storage = InMemoryPinBacking()
        let store = PinStore(backing: storage, alarm: PinStoreAlarm())
        #expect(store.record(peerID: "phone-a", publicKey: phone))
        #expect(store.lookup("phone-a") == .pinned(phone))
        #expect(store.lookup("phone-b") == .notPinned)

        storage.lockKeychain()
        #expect(!store.record(peerID: "phone-c", publicKey: mac))
        #expect(store.lookup("phone-a") == .pinned(phone), "a pin read before the Keychain locked was forgotten")
        #expect(store.lookup("phone-b") == .unreadable)

        storage.unlockKeychain()
        #expect(store.lookup("phone-b") == .notPinned)
    }

    @Test func aPresentedKeyIsCheckedAgainstThePinOrNotCheckedAtAll() {
        let storage = InMemoryPinBacking()
        let store = PinStore(backing: storage, alarm: PinStoreAlarm())
        #expect(store.record(peerID: "phone-a", publicKey: phone))

        #expect(store.check("phone-a", presenting: phone) == .matches)
        #expect(store.check("phone-a", presenting: mac) == .differs)
        #expect(store.check("phone-b", presenting: phone) == .notPinned)

        storage.lockKeychain()
        #expect(PinStore(backing: storage, alarm: PinStoreAlarm()).check("phone-a", presenting: phone) == .unreadable)
        storage.unlockKeychain()
        storage.store(Data("garbage".utf8), in: .primary)
        storage.store(nil, in: .backup)
        #expect(PinStore(backing: storage, alarm: PinStoreAlarm()).check("phone-a", presenting: phone) == .unreadable)
    }

    /// "Forget all" is the person asking for an empty store, and the only way out of a corrupt one on the Mac.
    @Test func forgettingEveryPeerClearsACorruptStore() {
        let storage = InMemoryPinBacking(primary: Data("garbage".utf8), backup: Data("garbage".utf8))
        let store = PinStore(backing: storage, alarm: PinStoreAlarm())
        #expect(store.isUnreadable)

        #expect(store.removeAll())

        #expect(store.unreadableState == nil)
        #expect(storage.stored(.primary) == nil)
        #expect(storage.stored(.backup) == nil)
        #expect(store.record(peerID: "phone-a", publicKey: phone))
        #expect(PinStore(backing: storage).peerIDs == ["phone-a"])
    }

    @Test func nothingStoredIsAnEmptyStore() {
        let store = PinStore(backing: InMemoryPinBacking())
        #expect(store.isEmpty)
        #expect(store.peerIDs.isEmpty)
    }

    /// `contains` is what the TLS verify block calls, before the peer's ID is known.
    @Test func aKeyThatIsPinnedIsFoundByTheKeyAlone() {
        let store = PinStore(backing: InMemoryPinBacking())
        #expect(store.record(peerID: "mac-1", publicKey: mac))
        #expect(store.record(peerID: "phone-1", publicKey: phone))

        #expect(store.peerIDs == ["mac-1", "phone-1"])
        #expect(store.contains(publicKey: mac))
        #expect(store.contains(publicKey: phone))
        #expect(!store.contains(publicKey: Data([0x04] + Array(repeating: 0xee, count: 64))))

        #expect(store.removeAll())
        #expect(store.isEmpty)
    }

    @Test func aStoreThatCannotBeReadRefusesToRecordAndKeepsTheOtherPins() {
        let storage = InMemoryPinBacking()
        #expect(PinStore(backing: storage).record(peerID: "phone-a", publicKey: phone))

        storage.lockKeychain()
        let store = PinStore(backing: storage)
        #expect(store.isUnreadable)
        #expect(!store.record(peerID: "phone-b", publicKey: mac))

        storage.unlockKeychain()
        #expect(store.record(peerID: "phone-b", publicKey: mac))
        #expect(store.peerIDs == ["phone-a", "phone-b"])
        #expect(PinStore(backing: storage).peerIDs == ["phone-a", "phone-b"])
    }

    @Test func aStoreThatCameUpLockedRecoversItsPinsOnTheNextLookup() {
        let storage = InMemoryPinBacking()
        #expect(PinStore(backing: storage).record(peerID: "phone-a", publicKey: phone))

        storage.lockKeychain()
        let store = PinStore(backing: storage)
        #expect(!store.contains(publicKey: phone))

        storage.unlockKeychain()
        #expect(store.contains(publicKey: phone))
        #expect(!store.isUnreadable)
    }

    @Test func aStoreIsReadAgainBeforeEveryChange() {
        let storage = InMemoryPinBacking()
        let stale = PinStore(backing: storage)
        let other = PinStore(backing: storage)
        #expect(other.record(peerID: "phone-a", publicKey: phone))

        #expect(stale.record(peerID: "phone-b", publicKey: mac))
        #expect(PinStore(backing: storage).peerIDs == ["phone-a", "phone-b"])
    }

    @Test func removalsAndClearingAreRefusedWhileTheStoreIsLocked() {
        let storage = InMemoryPinBacking()
        let store = PinStore(backing: storage)
        #expect(store.record(peerID: "phone-a", publicKey: phone))

        storage.lockKeychain()
        #expect(!store.remove(peerID: "phone-a"))
        #expect(!store.removeAll())

        storage.unlockKeychain()
        #expect(store.pin(for: "phone-a") == phone)
    }

    @Test func everyWriteLandsInTheBackupToo() {
        let storage = InMemoryPinBacking()
        let store = PinStore(backing: storage)
        #expect(store.record(peerID: "phone-a", publicKey: phone))
        #expect(storage.stored(.backup) == storage.stored(.primary))
        #expect(storage.stored(.backup) != nil)
    }

    @Test func aLostPrimaryIsRestoredFromTheBackup() {
        let storage = InMemoryPinBacking()
        #expect(PinStore(backing: storage).record(peerID: "phone-a", publicKey: phone))
        storage.store(nil, in: .primary)

        let store = PinStore(backing: storage)
        #expect(store.pin(for: "phone-a") == phone)
        #expect(store.record(peerID: "phone-b", publicKey: mac))
        #expect(storage.stored(.primary) != nil)
    }

    @Test func aCorruptPrimaryFallsBackToTheBackup() {
        let valid = InMemoryPinBacking()
        #expect(PinStore(backing: valid).record(peerID: "phone-a", publicKey: phone))
        let storage = InMemoryPinBacking(primary: Data("garbage".utf8), backup: valid.stored(.backup))

        #expect(PinStore(backing: storage).pin(for: "phone-a") == phone)
    }

    @Test func aBackupThatCannotBeWrittenDoesNotFailThePairing() {
        let storage = InMemoryPinBacking()
        storage.refuseWrites(to: [.backup])
        let store = PinStore(backing: storage)

        #expect(store.record(peerID: "phone-a", publicKey: phone))
        #expect(store.pin(for: "phone-a") == phone)
    }
}
