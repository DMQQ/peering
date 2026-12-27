import Foundation
import Network
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Where a paired Mac was last found")
struct RememberedHostsTests {
    private let temporary = TemporaryDefaults()
    private let key = "Peering.rememberedTailnetAddresses"

    @Test func addressesAreKeptPerMacAndReplacedNotMerged() {
        let book = RememberedAddressBook(key: key, defaults: temporary.make())
        book.store(["100.64.0.1", "100.64.0.2"], for: "mac-a")
        book.store(["100.64.0.9"], for: "mac-b")

        book.store(["100.64.0.3"], for: "mac-a")

        #expect(book.addresses(for: "mac-a") == ["100.64.0.3"])
        #expect(book.addresses(for: "mac-b") == ["100.64.0.9"])
        #expect(book.addresses(for: "mac-c").isEmpty)
    }

    @Test func noAddressesForgetsTheMac() throws {
        let defaults = temporary.make()
        let book = RememberedAddressBook(key: key, defaults: defaults)
        book.store(["100.64.0.1"], for: "mac-a")
        book.store(["100.64.0.9"], for: "mac-b")

        book.store([], for: "mac-a")

        let stored = try #require(defaults.data(forKey: key))
        #expect(try JSONDecoder().decode([String: [String]].self, from: stored) == ["mac-b": ["100.64.0.9"]])
    }

    @Test func eachKindOfAddressHasItsOwnBook() {
        let defaults = temporary.make()
        RememberedAddressBook(key: key, defaults: defaults).store(["100.64.0.1"], for: "mac-a")

        #expect(RememberedAddressBook(key: "Peering.rememberedHotspotAddress", defaults: defaults).addresses(for: "mac-a").isEmpty)
    }

    @Test func aBookWrittenByAnExistingBuildLoads() {
        let defaults = temporary.make()
        defaults.set(Data(#"{"mac-a":["100.64.0.1"]}"#.utf8), forKey: key)

        #expect(RememberedAddressBook(key: key, defaults: defaults).addresses(for: "mac-a") == ["100.64.0.1"])
    }

    @Test func aBonjourServiceAndATypedAddressBothComeBack() throws {
        let defaults = temporary.make()
        let service = NWEndpoint.service(name: "Studio", type: "_peering._tcp", domain: "local.", interface: nil)
        let address = NWEndpoint.hostPort(host: "192.168.1.20", port: 51515)
        RememberedLANHosts.save([
            "mac-a": DiscoveredHost(id: "mac-a", name: "Studio", endpoint: service, protocolVersion: 21, interfaceCount: 2),
            "mac-b": DiscoveredHost(id: "mac-b", name: "Laptop", endpoint: address, protocolVersion: nil, interfaceCount: 1),
        ], to: defaults)

        let loaded = RememberedLANHosts.load(from: defaults)

        let studio = try #require(loaded["mac-a"])
        #expect(studio.id == "mac-a")
        #expect(studio.name == "Studio")
        #expect(studio.endpoint == service)
        #expect(studio.protocolVersion == 21)
        #expect(studio.interfaceCount == 2)
        let laptop = try #require(loaded["mac-b"])
        #expect(laptop.name == "Laptop")
        #expect(laptop.endpoint == address)
        #expect(laptop.protocolVersion == nil)
        #expect(loaded.count == 2)
    }

    @Test func hostsWrittenByAnExistingBuildLoadAndAnEntryWithNoWayToDialIsLeftOut() throws {
        let defaults = temporary.make()
        let json = """
        {"mac-a":{"name":"Studio","serviceName":"Studio","serviceType":"_peering._tcp","interfaceCount":2,"protocolVersion":21},
         "mac-b":{"name":"Laptop","host":"192.168.1.20","port":51515,"interfaceCount":1},
         "mac-c":{"name":"Mini","interfaceCount":1}}
        """
        defaults.set(Data(json.utf8), forKey: "Peering.rememberedLANHosts")

        let loaded = RememberedLANHosts.load(from: defaults)

        #expect(Set(loaded.keys) == ["mac-a", "mac-b"])
        #expect(loaded["mac-a"]?.endpoint == .service(name: "Studio", type: "_peering._tcp", domain: "local.", interface: nil))
        #expect(loaded["mac-b"]?.endpoint == .hostPort(host: "192.168.1.20", port: 51515))
    }

    @Test func whatIsWrittenIsThePlainShapeAnExistingBuildReads() throws {
        let defaults = temporary.make()
        let address = NWEndpoint.hostPort(host: "192.168.1.20", port: 51515)
        RememberedLANHosts.save(
            ["mac-b": DiscoveredHost(id: "mac-b", name: "Laptop", endpoint: address, protocolVersion: 21, interfaceCount: 1)],
            to: defaults
        )

        let stored = try #require(defaults.data(forKey: "Peering.rememberedLANHosts"))
        let entry = try #require((try JSONSerialization.jsonObject(with: stored) as? [String: [String: Any]])?["mac-b"])

        #expect(entry["name"] as? String == "Laptop")
        #expect(entry["host"] as? String == "192.168.1.20")
        #expect(entry["port"] as? Int == 51515)
        #expect(entry["protocolVersion"] as? Int == 21)
        #expect(entry["interfaceCount"] as? Int == 1)
        #expect(entry.keys.sorted() == ["host", "interfaceCount", "name", "port", "protocolVersion"])
    }
}
