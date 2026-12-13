import Testing

@testable import RemoteCore

@Suite("Hotspot addresses")
struct HotspotAddressesTests {
    @Test("a Mac on the phone's hotspot is recognised, in plain and v4-mapped form")
    func recognisesHotspotClients() {
        #expect(HotspotAddresses.isHotspotClient("172.20.10.2"))
        #expect(HotspotAddresses.isHotspotClient("::ffff:172.20.10.14"))
    }

    @Test("the phone itself, the subnet's edges and other private ranges are not hotspot clients")
    func rejectsEverythingElse() {
        #expect(!HotspotAddresses.isHotspotClient("172.20.10.1"))
        #expect(!HotspotAddresses.isHotspotClient("172.20.10.15"))
        #expect(!HotspotAddresses.isHotspotClient("172.20.11.2"))
        #expect(!HotspotAddresses.isHotspotClient("192.168.1.20"))
        #expect(!HotspotAddresses.isHotspotClient("100.96.94.121"))
    }

    @Test("the hotspot entry is picked out of what the Mac announced")
    func picksTheHotspotEntry() {
        let announced = ["192.168.1.20:51515", "100.96.94.121:51515", "172.20.10.2:51515", "[fd7a:115c:a1e0::a446:5e7a]:51515"]
        #expect(HotspotAddresses.pick(from: announced) == "172.20.10.2:51515")
    }

    @Test("a Mac not on a hotspot has no hotspot entry")
    func nothingWhenAbsent() {
        #expect(HotspotAddresses.pick(from: ["192.168.1.20:51515", "100.96.94.121:51515"]) == nil)
    }
}
