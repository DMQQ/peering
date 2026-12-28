import Foundation
import RemoteCoreTestSupport
import Testing

@testable import PeeringKit
@testable import RemoteCore

@Suite("What the Mac's window says while its paired phones cannot be read")
struct PairedDevicesWatchTests {
    private let phone = Data([0x04] + Array(repeating: 0xcd, count: 64))

    private func store(over storage: InMemoryPinBacking) -> PinStore {
        PinStore(backing: storage, alarm: PinStoreAlarm())
    }

    private func storageHoldingOnePhone() -> InMemoryPinBacking {
        let storage = InMemoryPinBacking()
        #expect(store(over: storage).record(peerID: "phone-a", publicKey: phone))
        return storage
    }

    @Test func aStoreThatReadsShowsNothing() {
        var watch = PairedDevicesWatch()
        let listIsStale = watch.storeSays(store(over: storageHoldingOnePhone()).unreadableState)
        #expect(watch.card == nil)
        #expect(!listIsStale)
    }

    @Test func aLockedKeychainIsSaidWithoutAResetAndIsReadAgain() {
        let storage = storageHoldingOnePhone()
        storage.lockKeychain()
        var watch = PairedDevicesWatch()
        _ = watch.storeSays(store(over: storage).unreadableState)
        #expect(watch.card == .keychainUnavailable)
        #expect(watch.card?.offersReset == false)
        #expect(watch.card?.clearsItself == true)
    }

    @Test func bytesThatDoNotDecodeOfferTheResetAndAreNotReadAgain() {
        let storage = InMemoryPinBacking(primary: Data("not json at all".utf8))
        var watch = PairedDevicesWatch()
        _ = watch.storeSays(store(over: storage).unreadableState)
        #expect(watch.card == .corrupt)
        #expect(watch.card?.offersReset == true)
        #expect(watch.card?.clearsItself == false)
    }

    /// The list was taken while the store could not say who is paired, so it is empty until read again.
    @Test func whenTheKeychainUnlocksTheCardLeavesAndTheListIsReadAgain() {
        let storage = storageHoldingOnePhone()
        storage.lockKeychain()
        let pins = store(over: storage)
        var watch = PairedDevicesWatch()
        let staleWhileLocked = watch.storeSays(pins.unreadableState)
        #expect(pins.peerIDs.isEmpty)

        storage.unlockKeychain()
        let staleOnceUnlocked = watch.storeSays(pins.unreadableState)
        #expect(!staleWhileLocked)
        #expect(staleOnceUnlocked)
        #expect(watch.card == nil)
        #expect(pins.peerIDs == ["phone-a"])
    }

    @Test func aKeychainThatUnlocksOntoDamagedBytesTurnsIntoTheResetCard() {
        let storage = InMemoryPinBacking(primary: Data("garbage".utf8))
        storage.lockKeychain()
        let pins = store(over: storage)
        var watch = PairedDevicesWatch()
        _ = watch.storeSays(pins.unreadableState)
        #expect(watch.card == .keychainUnavailable)

        storage.unlockKeychain()
        let listIsStale = watch.storeSays(pins.unreadableState)
        #expect(watch.card == .corrupt)
        #expect(!listIsStale)
    }

    @Test func aResetOfDamagedBytesTakesTheCardDown() {
        let pins = store(over: InMemoryPinBacking(primary: Data("garbage".utf8)))
        var watch = PairedDevicesWatch()
        _ = watch.storeSays(pins.unreadableState)

        #expect(pins.resetCorrupt())
        let listIsStale = watch.storeSays(pins.unreadableState)
        #expect(watch.card == nil)
        #expect(listIsStale)
    }

    /// A locked keychain refuses the reset, so the card must not have offered one and must still be up after it.
    @Test func aRefusedResetLeavesTheCardUp() {
        let storage = storageHoldingOnePhone()
        storage.lockKeychain()
        let pins = store(over: storage)
        var watch = PairedDevicesWatch()

        #expect(!pins.resetCorrupt())
        _ = watch.storeSays(pins.unreadableState)
        #expect(watch.card == .keychainUnavailable)
        #expect(storage.stored(.primary) != nil)
    }

    /// Every start of the server makes a new store, and each one that cannot be read raises the alarm again.
    @Test func anUnreadableStoreIsCountedOncePerLaunch() {
        var watch = PairedDevicesWatch()
        let first = watch.alarmRaised()
        let second = watch.alarmRaised()
        let third = watch.alarmRaised()
        #expect(first)
        #expect(!second)
        #expect(!third)
    }
}
