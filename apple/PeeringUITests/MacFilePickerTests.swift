//
//  MacFilePickerTests.swift
//  PeeringUITests
//
//  The dock's Get file opens the Mac's folders in a sheet for bringing a file to this phone:
//  it says how, offers nothing that would change the Mac, and a tapped file starts downloading
//  rather than opening a preview.
//

import XCTest

final class MacFilePickerTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func openPicker() -> XCUIApplication {
        let app = SeededAgentChat.launch(scenario: "empty")
        SentCommands.openTrackpad(app)
        SentCommands.dockButton("Get file", in: app).tap()
        XCTAssertTrue(app.staticTexts["notes.txt"].waitForExistence(timeout: 10), "The picker did not list the Mac's home folder:\n\(app.debugDescription)")
        return app
    }

    @MainActor
    func testThePickerSaysHowAndOffersNothingThatChangesTheMac() throws {
        let app = openPicker()
        let hint = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Tap a file to save it'")).firstMatch
        XCTAssertTrue(hint.exists, "The picker should say what a tap does")
        XCTAssertFalse(app.buttons["New file or folder"].exists, "A picker must not make things on the Mac")
        XCTAssertFalse(app.buttons["Send a file or a folder here"].exists, "A picker must not upload to the Mac")

        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["notes.txt"].waitForNonExistence(timeout: 5), "Done should close the picker")
    }

    @MainActor
    func testATappedFileStartsDownloadingInsteadOfOpening() throws {
        let app = openPicker()
        app.staticTexts["notes.txt"].tap()

        let progress = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Downloading'")).firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 5), "Tapping a file should start its download:\n\(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["notes.txt"].exists, "The file should not open a preview page over the list")
    }

    @MainActor
    func testAFolderOpensInPlaceAndTheBackButtonGoesUpInPlace() throws {
        let app = openPicker()
        XCTAssertTrue(app.navigationBars["Home"].exists, "The home folder should be titled Home:\n\(app.debugDescription)")
        XCTAssertFalse(app.buttons["Back to Home"].exists, "Home is as far up as the picker goes")

        app.staticTexts["Projects"].tap()
        XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: 5), "The bar should name the folder the list moved to:\n\(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["orders-service"].waitForExistence(timeout: 5), "The folder's listing should replace the list:\n\(app.debugDescription)")
        XCTAssertFalse(app.staticTexts["notes.txt"].exists, "The home folder's rows should be gone, not on a page underneath")
        XCTAssertTrue(app.buttons["Done"].exists, "The way out stays where it was")

        let back = app.buttons["Back to Home"]
        XCTAssertTrue(back.waitForExistence(timeout: 3), "A folder below home should offer the way up:\n\(app.debugDescription)")
        back.tap()
        XCTAssertTrue(app.navigationBars["Home"].waitForExistence(timeout: 5), "Going up should retitle the same page:\n\(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["notes.txt"].waitForExistence(timeout: 5), "Going up should list the home folder again:\n\(app.debugDescription)")
        XCTAssertFalse(app.buttons["Back to Home"].exists, "Home is as far up as the picker goes")
    }
}
