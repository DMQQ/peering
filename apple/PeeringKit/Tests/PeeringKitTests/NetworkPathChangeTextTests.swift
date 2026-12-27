import Testing
@testable import PeeringKit

struct NetworkPathChangeTextTests {
    private func path(_ interfaces: Set<NetworkPathSnapshot.Interface>, online: Bool = true) -> NetworkPathSnapshot {
        NetworkPathSnapshot(isSatisfied: online, interfaces: interfaces)
    }

    @Test("the line names every interface, since the one traffic prefers can stay the same while another comes and goes")
    func aSecondInterfaceArrivingIsNamed() {
        #expect(path([.wifi, .cellular]).changeText(from: path([.wifi])) == "wifi and cellular, was wifi")
        #expect(path([.wifi]).changeText(from: path([.cellular, .wifi])) == "wifi, was wifi and cellular")
    }

    @Test func goingOfflineAndComingBackAreNamed() {
        #expect(path([], online: false).changeText(from: path([.wifi])) == "offline, was wifi")
        #expect(path([.cellular]).changeText(from: path([], online: false)) == "cellular, was offline")
    }

    @Test func aPathThatIsUpWithNoInterfaceNamedSaysSo() {
        #expect(path([]).changeText(from: path([.wired])) == "no interface named, was wired")
    }

    @Test func theFirstReadingHasNothingBeforeIt() {
        #expect(path([.wifi]).changeText(from: nil) == "wifi")
    }

    @Test func interfacesAreAlwaysNamedInTheSameOrder() {
        #expect(path([.other, .cellular, .wired, .wifi]).changeText(from: nil) == "wired, wifi, cellular and other")
    }
}
