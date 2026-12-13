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
    func testAFolderOpensAsItsOwnPage() throws {
        let app = openPicker()
        XCTAssertTrue(app.navigationBars["Home"].exists, "The home folder should be titled Home:\n\(app.debugDescription)")
        app.staticTexts["Projects"].tap()
        XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: 5), "A folder should open as a page titled with its name:\n\(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["orders-service"].waitForExistence(timeout: 5), "The folder's listing should show:\n\(app.debugDescription)")
    }
}
