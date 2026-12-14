import Darwin
import Foundation
import Testing

@testable import RemoteCore

@Suite("This device's own addresses as it reads them from its interfaces")
struct HostCandidatesCurrentTests {
    @Test("what the interfaces list is up, not loopback, and written as numbers")
    func interfaceAddressesAreUsable() {
        for address in HostCandidates.interfaceAddresses() {
            #expect(!address.interface.isEmpty)
            #expect(AddressScope(host: address.host) != .loopback, "\(address.interface) \(address.host)")
        }
    }

    @Test("the current candidates all end in the port asked for, and a phone is offered no private or tailnet address")
    func currentCandidates() {
        for entry in HostCandidates.current(port: 4433, includeLocal: true) {
            #expect(DirectCandidates.parse(entry)?.port == 4433, "\(entry)")
        }
        for entry in HostCandidates.current(port: 4433, includeLocal: false) {
            let host = DirectCandidates.parse(entry)?.host ?? ""
            #expect(AddressScope(host: host) == .global && AddressScope.isNativeIPv6(host), "\(entry)")
        }
    }

    @Test("this device is on a tailnet exactly when one of its interfaces says so")
    func tailnetFollowsTheInterfaces() {
        #expect(HostCandidates.thisDeviceOnTailnet() == HostCandidates.thisDeviceOnTailnet(HostCandidates.interfaceAddresses()))
    }

    @Test("every global IPv6 address the candidates list offers is one the Mac knocks from")
    func offeredAddressesAreKnockedFrom() {
        let addresses = HostCandidates.interfaceAddresses()
        let offered = HostCandidates.select(from: addresses, port: 1, includeLocal: false).compactMap { DirectCandidates.parse($0)?.host }
        let taken = HostCandidates.knockSources(from: addresses, sendingFrom: nil).map { address -> String in
            var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            var copy = address
            inet_ntop(AF_INET6, &copy, &buffer, socklen_t(buffer.count))
            return String(cString: buffer)
        }
        #expect(Set(offered).isSubset(of: Set(taken)))
    }

    @Test("the address packets to the internet leave from, when there is one, is one of this device's own")
    func sendingAddressIsOwn() {
        guard let sending = HostCandidates.ipv6SendingAddress() else { return }
        #expect(HostCandidates.interfaceAddresses().contains { $0.host == sending || $0.host.hasPrefix(sending) })
    }
}
