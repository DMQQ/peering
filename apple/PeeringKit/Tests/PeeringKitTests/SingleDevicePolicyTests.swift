import Testing
@testable import PeeringKit

@Suite("One device at a time")
struct SingleDevicePolicyTests {
    @Test func anEmptyMacAdmitsAnyone() {
        #expect(SingleDevicePolicy.decide(newcomer: "b", others: []) == .admit(evicting: []))
    }

    @Test func aPresentPhoneTurnsASecondDeviceAway() {
        let others = [SingleDevicePolicy.Peer(clientID: "a", silence: 1)]
        #expect(SingleDevicePolicy.decide(newcomer: "b", others: others) == .refuse)
    }

    @Test func aSilentPhoneIsReplaced() {
        let others = [SingleDevicePolicy.Peer(clientID: "a", silence: 25)]
        #expect(SingleDevicePolicy.decide(newcomer: "b", others: others) == .admit(evicting: ["a"]))
    }

    @Test func theSamePhoneOnAnotherRouteIsNotARival() {
        let others = [SingleDevicePolicy.Peer(clientID: "a", silence: 0)]
        #expect(SingleDevicePolicy.decide(newcomer: "a", others: others) == .admit(evicting: []))
    }

    @Test func onePresentPhoneAmongStaleOnesStillRefuses() {
        let others = [SingleDevicePolicy.Peer(clientID: "a", silence: 40), SingleDevicePolicy.Peer(clientID: "c", silence: 2)]
        #expect(SingleDevicePolicy.decide(newcomer: "b", others: others) == .refuse)
    }

    @Test("a silent phone keeps the Mac for 20 seconds in the foreground and 180 in the background", arguments: [
        (19.9, false, false), (20, false, true), (179.9, true, false), (180, true, true),
    ])
    func theSilenceAPhoneIsAllowed(silence: Double, inBackground: Bool, isReplaced: Bool) {
        let others = [SingleDevicePolicy.Peer(clientID: "a", silence: silence, inBackground: inBackground)]
        #expect(SingleDevicePolicy.decide(newcomer: "b", others: others) == (isReplaced ? .admit(evicting: ["a"]) : .refuse))
    }

    @Test func aPairedPhoneCanTakeOverFromAPresentOne() {
        let others = [SingleDevicePolicy.Peer(clientID: "a", silence: 1)]
        #expect(SingleDevicePolicy.decide(newcomer: "b", others: others, takesOver: true) == .admit(evicting: ["a"]))
    }
}

@Suite("A phone connecting again ends the session it left behind")
struct SingleDeviceOwnLeftoverTests {
    @Test("its own session that went to the background is a leftover")
    func backgroundedIsLeftover() {
        #expect(SingleDevicePolicy.isOwnLeftover(.init(clientID: "phone", silence: 0.5, inBackground: true), of: "phone"))
    }

    @Test("its own session silent past a few seconds is a leftover")
    func silentIsLeftover() {
        #expect(SingleDevicePolicy.isOwnLeftover(.init(clientID: "phone", silence: SingleDevicePolicy.ownLeftoverAfter), of: "phone"))
    }

    @Test("its own live race leg is kept")
    func liveLegKept() {
        #expect(!SingleDevicePolicy.isOwnLeftover(.init(clientID: "phone", silence: 0.8), of: "phone"))
    }

    @Test("another device's session is never its leftover")
    func otherDeviceKept() {
        #expect(!SingleDevicePolicy.isOwnLeftover(.init(clientID: "tablet", silence: 500, inBackground: true), of: "phone"))
    }
}
