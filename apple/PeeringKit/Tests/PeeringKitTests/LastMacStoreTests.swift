import Foundation
import Testing

@testable import PeeringKit

@Suite("Last Mac store: ID and name kept as one record")
struct LastMacStoreTests {
    private let defaults: UserDefaults
    private let store: LastMacStore

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "LastMacStoreTests.\(UUID().uuidString)"))
        store = LastMacStore(defaults: defaults)
    }

    @Test("nothing recorded reads as no last Mac")
    func empty() {
        #expect(store.lastMac == nil)
    }

    @Test("a dial records the name and the ID together")
    func dialRecordsBoth() {
        store.recordDial(name: "Studio", lastMacID: .remember("mac-1"))
        #expect(store.lastMac == .init(hostID: "mac-1", name: "Studio"))
    }

    @Test("a dial that forgets the ID drops the previous Mac's ID, so its name is not paired with another Mac's ID")
    func forgetDropsOldID() {
        store.recordDial(name: "Studio", lastMacID: .remember("mac-1"))
        store.recordDial(name: "10.0.0.5:51515", lastMacID: .forget)
        #expect(store.lastMac == .init(hostID: nil, name: "10.0.0.5:51515"))
    }

    @Test("the handshake replaces both with the Mac's own")
    func handshake() {
        store.recordDial(name: "10.0.0.5:51515", lastMacID: .forget)
        store.recordHandshake(hostID: "mac-2", name: "Office")
        #expect(store.lastMac == .init(hostID: "mac-2", name: "Office"))
    }

    @Test("a rename changes the name and keeps the ID")
    func rename() {
        store.recordHandshake(hostID: "mac-2", name: "Office")
        store.recordName("Desk")
        #expect(store.lastMac == .init(hostID: "mac-2", name: "Desk"))
    }

    @Test("an empty ID or name written by an older build reads as absent")
    func emptyStringsAreAbsent() {
        defaults.set("", forKey: LastMacStore.hostIDKey)
        defaults.set("", forKey: LastMacStore.nameKey)
        #expect(store.lastMac == nil)
    }

    @Test("the keys are the ones shipped builds wrote, so an update still resumes the same Mac")
    func keysUnchanged() {
        #expect(LastMacStore.hostIDKey == "Peering.lastHostID")
        #expect(LastMacStore.nameKey == "Peering.lastHostName")
    }
}
