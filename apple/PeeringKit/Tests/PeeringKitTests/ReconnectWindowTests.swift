import Foundation
import PeeringKit
import Testing

struct ReconnectWindowTests {
    private let began = ContinuousClock.now

    @Test func aSilentMacUsesUpTheWindow() {
        #expect(!ReconnectWindow.hasPassed(since: began, now: began + .seconds(89), window: 90, isAwaitingCode: false))
        #expect(ReconnectWindow.hasPassed(since: began, now: began + .seconds(90), window: 90, isAwaitingCode: false))
    }

    @Test func aMacWaitingForTheCodeHasAnswered() {
        #expect(!ReconnectWindow.hasPassed(since: began, now: began + .seconds(170), window: 90, isAwaitingCode: true))
    }

    @Test func nothingBeingReconnectedNeverRunsOut() {
        #expect(!ReconnectWindow.hasPassed(since: nil, now: began, window: 90, isAwaitingCode: false))
    }
}
