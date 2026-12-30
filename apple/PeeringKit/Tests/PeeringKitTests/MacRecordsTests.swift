import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite struct MacRecordsTests {
    private static let chat = UUID()

    private func fill(_ hostID: String, name: String, in defaults: UserDefaults) throws {
        ChosenSourceStore.save(.display(1), hostID: hostID, to: defaults)
        MosaicArrangementStore.save([MosaicChoice(source: .display(1)), MosaicChoice(source: .display(2))], hostID: hostID, to: defaults)
        ApplicationFavourites(hostID: hostID, defaults: defaults).toggle("app")
        ApplicationUsage(hostID: hostID, defaults: defaults).record("app")
        SessionModeMemory(defaults: defaults).remember(try #require(SessionMode.allCases.first), for: hostID)
        HostPlatformMemory(defaults: defaults).remember(.windows, forHostID: hostID)
        var pictures = HostPictures(defaults: defaults)
        pictures.remember(model: "iMac19,1", forHost: hostID)
        pictures.setPick("macMini", forHost: hostID)
        ReportedMacSettings(defaults: defaults).remember(HostSettings(keepMacAwake: true), forHost: hostID)
        RememberedAddressBook.tailnet(in: defaults).store(["100.64.0.1"], for: hostID)
        RememberedAddressBook.hotspot(in: defaults).store(["172.20.10.2"], for: hostID)
        AgentChatNames(defaults: defaults, hostKey: hostID).setName("typed", for: Self.chat)
        try AgentGuardStore(defaults: defaults, hostKey: hostID).setCap(AgentSpendingCap(costUSD: 5), for: Self.chat)
        FolderMemory(defaults: defaults).remember("/work", forHostID: name)
        FolderMemory(defaults: defaults).remember("/work", forHostID: hostID)
        var dock = DockLayout(stored: defaults.string(forKey: DockLayout.storageKey) ?? "")
        dock.setPins([.init(bundleIdentifier: "app", title: "App")], host: hostID)
        dock.save(to: defaults)
        AgentFolderHistory.record(directory: "/\(name)", agentID: "claude", macName: name, in: defaults)
    }

    /// Any stored key or value that still names the Mac, so a store added later and left out of `erase` is caught once it is filled above.
    private func traces(of hostID: String, in defaults: UserDefaults) -> [String] {
        defaults.dictionaryRepresentation().keys.filter { key in
            if key.contains(hostID) { return true }
            guard let value = defaults.object(forKey: key) else { return false }
            if let data = value as? Data { return String(decoding: data, as: UTF8.self).contains(hostID) }
            return String(describing: value).contains(hostID)
        }
    }

    @Test func forgettingAMacLeavesNothingNamingItAndKeepsTheOther() throws {
        let temporary = TemporaryDefaults()
        let defaults = temporary.make()
        try fill("mac-gone", name: "Studio-gone", in: defaults)
        try fill("mac-kept", name: "Laptop", in: defaults)
        LastActivity(kind: .chat, id: Self.chat, hostID: "mac-gone", title: "t", openedAt: .now).save(to: defaults)
        LastMacStore(defaults: defaults).recordHandshake(hostID: "mac-gone", name: "Studio-gone")
        let keptBefore = traces(of: "mac-kept", in: defaults).sorted()
        #expect(traces(of: "mac-gone", in: defaults).count >= 17)

        MacRecords.erase(hostID: "mac-gone", names: ["Studio-gone"], from: defaults)

        #expect(traces(of: "mac-gone", in: defaults) == [])
        #expect(traces(of: "Studio-gone", in: defaults) == [])
        #expect(traces(of: "mac-kept", in: defaults).sorted() == keptBefore)
        #expect(FolderMemory(defaults: defaults).folder(forHostID: "mac-kept") == "/work")
    }

    @Test func onlyAMacNeitherPairedNorInUseIsLeftBehind() {
        #expect(MacRecords.leftBehind(known: ["paired", "pairing-now", "gone"], paired: ["paired"], inUse: ["pairing-now"]) == ["gone"])
    }

    /// A locked phone cannot read its pins, and would otherwise lose everything about every Mac.
    @Test func nothingIsLeftBehindWhileThePinsCannotBeRead() {
        #expect(MacRecords.leftBehind(known: ["paired", "gone"], paired: nil, inUse: []) == [])
    }

    @Test func foldersOfAnotherMacWithTheSameNameStay() throws {
        let temporary = TemporaryDefaults()
        let defaults = temporary.make()
        try fill("mac-gone", name: "MacBook Pro", in: defaults)

        MacRecords.erase(hostID: "mac-gone", names: ["MacBook Pro"], sharedNames: ["MacBook Pro"], from: defaults)

        #expect(FolderMemory(defaults: defaults).folder(forHostID: "MacBook Pro") == "/work")
        #expect(AgentFolderHistory.load(from: defaults).map(\.path) == ["/MacBook Pro"])
    }

    @Test func theMacUsedLastIsKeptWhenAnotherIsForgotten() {
        let temporary = TemporaryDefaults()
        let defaults = temporary.make()
        LastMacStore(defaults: defaults).recordHandshake(hostID: "mac-kept", name: "Laptop")

        MacRecords.erase(hostID: "mac-gone", names: ["Laptop"], from: defaults)

        #expect(LastMacStore(defaults: defaults).lastMac?.hostID == "mac-kept")
    }
}
