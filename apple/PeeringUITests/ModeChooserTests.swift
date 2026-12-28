import XCTest

final class ModeChooserTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTheChooserNamesItsMacAndClosesBackToThePicture() throws {
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: ["-Peering.seedConnectState", "noMacs", "-Peering.seedMacName", "Studio"])
        let mode = app.buttons["Mode"]
        // By place, not by label: the pill stands at the top middle whatever it is showing.
        let pill = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.09))
        XCTAssertTrue(app.buttons["Open Mac terminals"].waitForExistence(timeout: 15), "\(app.debugDescription)")
        keep("picture")
        pill.tap()
        XCTAssertTrue(mode.waitForExistence(timeout: 5), "\(app.debugDescription)")
        mode.tap()

        let close = app.navigationBars["Studio"].buttons["Close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5), "The chooser should name its Mac and offer a way out. \(app.debugDescription)")
        XCTAssertTrue(close.isHittable)
        let name = app.navigationBars["Studio"].staticTexts["Studio"]
        XCTAssertTrue(name.exists && name.isHittable, "The Mac's name should be drawn, not only spoken.")
        keep("chooser")
        close.tap()
        XCTAssertTrue(app.buttons["Open Mac terminals"].waitForExistence(timeout: 5), "Closing should return to the picture.")
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "The picture has no bar of its own.")
        keep("picture-again")
    }

    @MainActor
    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
