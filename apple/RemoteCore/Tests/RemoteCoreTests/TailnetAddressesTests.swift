import Testing

@testable import RemoteCore

@Suite("Which announced addresses are kept for a Tailscale dial")
struct TailnetAddressesTests {
    @Test("only Tailscale addresses are kept, IPv4 first")
    func keepsTailnetIPv4First() {
        let announced = ["192.168.1.20:51515", "fd7a:115c:a1e0::12:51515", "100.101.102.103:51515", "2a01:4f9::1:51515"]
        #expect(TailnetAddresses.pick(from: announced) == ["100.101.102.103:51515", "fd7a:115c:a1e0::12:51515"])
    }

    @Test("a Mac with no Tailscale address leaves nothing to keep")
    func nothingWithoutTailnet() {
        #expect(TailnetAddresses.pick(from: ["192.168.1.20:51515", "[::1]:x"]).isEmpty)
    }

    @Test("the first two are kept when more are announced")
    func capped() {
        let announced = ["100.64.0.1:1", "100.64.0.2:1", "100.64.0.3:1"]
        #expect(TailnetAddresses.pick(from: announced) == ["100.64.0.1:1", "100.64.0.2:1"])
    }
}

@Suite("A typed Tailscale address joining the announced ones")
struct TailnetTypedAddressTests {
    @Test("a typed address leads its family and keeps the announced other family")
    func typedLeads() {
        let remembered = ["100.64.0.9:51515", "fd7a:115c:a1e0::12:51515"]
        #expect(TailnetAddresses.adding(typed: "100.96.94.121:51515", to: remembered) == ["100.96.94.121:51515", "100.64.0.9:51515"])
    }

    @Test("typing an address already remembered does not repeat it")
    func noDuplicate() {
        #expect(TailnetAddresses.adding(typed: "100.96.94.121:51515", to: ["100.96.94.121:51515"]) == ["100.96.94.121:51515"])
    }

    @Test("a typed address outside the Tailscale range is not kept")
    func outsideRangeDropped() {
        #expect(TailnetAddresses.adding(typed: "192.168.1.20:51515", to: []).isEmpty)
    }
}
