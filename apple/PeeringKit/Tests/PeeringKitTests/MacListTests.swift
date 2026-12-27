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

@Test("Every paired Mac and every Mac found is listed once, whichever is open or reachable")
func nothingPairedOrFoundIsLeftOut() {
    let paired = ["a", "b", "c"]
    let nearby = ["b", "new"]
    for active in [nil, "a", "b", "gone"] {
        for reachable: Set<String> in [[], ["a"], ["a", "b", "c"]] {
            let listed = MacList.ordered(paired: paired, nearby: nearby, active: active, reachable: reachable).map(\.hostID)
            #expect(listed.sorted() == ["a", "b", "c", "new"])
        }
    }
}

@Test("The line under the list counts the Macs found that have a card")
func theFoundCountIsTakenOffTheCards() {
    let cards = MacList.ordered(paired: ["home", "office"], nearby: ["home", "guest"], active: nil, reachable: [])
    #expect(MacList.foundNearby(["home", "guest"], among: cards) == 2)
}

@Test("A Mac found with no card is not counted, so the line cannot name a Mac the list does not draw")
func aFoundMacWithoutACardIsNotCounted() {
    let cards = MacList.ordered(paired: ["home"], nearby: [], active: nil, reachable: [])
    #expect(MacList.foundNearby(["home", "stray"], among: cards) == 1)
    #expect(MacList.foundNearby(["stray"], among: []) == 0)
}

@Test("A Mac the search reports twice is counted once")
func aMacReportedTwiceIsCountedOnce() {
    let cards = MacList.ordered(paired: ["home"], nearby: ["home", "home"], active: nil, reachable: [])
    #expect(MacList.foundNearby(["home", "home"], among: cards) == 1)
}
