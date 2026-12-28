import XCTest

final class AddMacSheetTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAFailureFromAnotherMacIsNotRepeatedInTheSheet() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-Peering.hasSeenWelcome", "1", "-Peering.hasDismissedFirstConnection", "1", "-Peering.hasSeenTourConnect", "1",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-Peering.seedConnectState", "macsNearby",
            // The free plan answers a dial with the paywall.
            "-Peering.developerPlanOverride", "pro",
            "-Peering.lastSeenWhatsNew", "2026-10-11",
            "-Peering.resumeWhenReachable", "0", "-Peering.lastHostID", "", "-Peering.lastHostName", "",
        ]
        app.launch()

        let studio = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mac Studio'")).firstMatch
        XCTAssertTrue(studio.waitForExistence(timeout: 10), "\(app.debugDescription)")
        // Near its top: the middle of the card is its row of shortcuts.
        studio.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.1)).tap()
        let dismiss = app.buttons["Dismiss"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 60), "The pretend Mac cannot be reached, so the dial should fail.")
        dismiss.tap()
        XCTAssertTrue(dismiss.waitForNonExistence(timeout: 5))

        app.buttons["Add a Mac"].tap()
        XCTAssertTrue(app.staticTexts["Choose your Mac"].waitForExistence(timeout: 5), "\(app.debugDescription)")
        let sheetFailure = app.scrollViews.containing(.staticText, identifier: "Choose your Mac").staticTexts
            .matching(NSPredicate(format: "label BEGINSWITH 'Peering could not find this Mac'")).firstMatch
        XCTAssertFalse(sheetFailure.exists, "Nothing has been dialled from the sheet yet.")
    }
}
