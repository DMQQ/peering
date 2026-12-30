import XCTest

final class HeaderClosesKeyboardTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testOpeningTheHeaderPutsTheKeyboardAndItsKeysAway() throws {
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: ["-Peering.seedMacName", "Studio"])
        SentCommands.dockButton("Keyboard", in: app).tap()
        let close = app.buttons["Hide keyboard"]
        XCTAssertTrue(close.waitForExistence(timeout: 5), "The keyboard's keys never came up:\n\(app.debugDescription)")

        app.buttons["Studio"].firstMatch.tap()

        XCTAssertTrue(app.buttons["Lock the Mac"].waitForExistence(timeout: 3) || app.buttons["Take screenshot"].exists, "The header did not open")
        XCTAssertTrue(close.waitForNonExistence(timeout: 3), "The keyboard's keys stayed up under the open header")
    }
}
