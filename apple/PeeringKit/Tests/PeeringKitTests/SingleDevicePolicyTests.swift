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

    @Test func aBackgroundedPhoneKeepsTheMacLongerThanAForegroundOne() {
        let others = [SingleDevicePolicy.Peer(clientID: "a", silence: 60, inBackground: true)]
        #expect(SingleDevicePolicy.decide(newcomer: "b", others: others) == .refuse)
    }

    @Test func aBackgroundedPhoneThatNeverReturnsIsReplacedEventually() {
        let others = [SingleDevicePolicy.Peer(clientID: "a", silence: 200, inBackground: true)]
        #expect(SingleDevicePolicy.decide(newcomer: "b", others: others) == .admit(evicting: ["a"]))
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
