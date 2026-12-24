import Testing
@testable import PeeringKit

@Test("The open Mac comes first, then paired ones that are up, then new ones nearby, then paired ones that are away")
func macsAreOrderedByHowReadyTheyAre() {
    let list = MacList.ordered(paired: ["away", "up", "open"], nearby: ["new", "up"], active: "open", reachable: ["up", "open"])
    #expect(list.map(\.hostID) == ["open", "up", "new", "away"])
    #expect(list.map(\.isPaired) == [true, true, false, true])
}

@Test("A paired Mac seen nearby is listed once")
func aPairedMacNearbyIsNotListedTwice() {
    let list = MacList.ordered(paired: ["a"], nearby: ["a"], active: nil, reachable: ["a"])
    #expect(list.map(\.hostID) == ["a"])
}

@Test("Paired Macs keep their own order within a group")
func orderWithinAGroupIsKept() {
    let list = MacList.ordered(paired: ["b", "a"], nearby: [], active: nil, reachable: [])
    #expect(list.map(\.hostID) == ["b", "a"])
}
