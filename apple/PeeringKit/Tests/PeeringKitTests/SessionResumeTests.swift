import XCTest
@testable import PeeringKit
import RemoteCore

/// What a failed connection does to the session it belonged to.
final class SessionResumeTests: XCTestCase {
    func testAColdLaunchRestoreStopsAfterItsFirstFailedConnection() {
        XCTAssertEqual(
            SessionResume.failureAction(hasBeenReady: false),
            .stopAndShowFailure
        )
    }

    func testADroppedLiveSessionKeepsItsReconnectLadderAfterAFailedAttempt() {
        XCTAssertEqual(
            SessionResume.failureAction(hasBeenReady: true),
            .retrySilently
        )
    }
}
