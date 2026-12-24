import Foundation
import Testing
@testable import PeeringKit

@Suite struct LaunchedAppMemoryTests {
    private let now = Date(timeIntervalSince1970: 1000)

    @Test func theSourceTheMacSwitchedToIsKnownAsTheAppAskedFor() {
        var launches = PendingLaunches()
        launches.begin("com.apple.TestFlight", at: now)
        launches.adopt(sourceID: "application:42", at: now.addingTimeInterval(1))
        #expect(launches.bundleIdentifier(ofSource: "application:42") == "com.apple.TestFlight")
        #expect(launches.bundleIdentifier(ofSource: "application:7") == nil)
    }

    @Test func theLatestAskWinsWhenTwoAreWaiting() {
        var launches = PendingLaunches()
        launches.begin("first", at: now)
        launches.begin("second", at: now.addingTimeInterval(1))
        launches.adopt(sourceID: "application:42", at: now.addingTimeInterval(2))
        #expect(launches.bundleIdentifier(ofSource: "application:42") == "second")
    }

    @Test func theNameOutlivesTheWaitForTheLaunch() {
        var launches = PendingLaunches()
        launches.begin("com.apple.TestFlight", at: now)
        launches.adopt(sourceID: "application:42", at: now)
        launches.prune(at: now.addingTimeInterval(PendingLaunches.timeout + 1))
        #expect(launches.bundleIdentifier(ofSource: "application:42") == "com.apple.TestFlight")
    }

    @Test func anAskThatTimedOutNamesNothing() {
        var launches = PendingLaunches()
        launches.begin("com.apple.TestFlight", at: now)
        launches.adopt(sourceID: "application:42", at: now.addingTimeInterval(PendingLaunches.timeout + 1))
        #expect(launches.bundleIdentifier(ofSource: "application:42") == nil)
    }
}
