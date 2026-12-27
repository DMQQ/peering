//
//  MacFilePickerTests.swift
//  PeeringUITests
//
//  The dock's Files opens the Mac's folders in a sheet over the session: it sends files to the Mac
//  but makes, renames and deletes nothing there, a folder opens in place, and a tapped file opens
//  its preview, which offers the download.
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
        SentCommands.dockButton("Files", in: app).tap()
        XCTAssertTrue(app.staticTexts["notes.txt"].waitForExistence(timeout: 10), "The picker did not list the Mac's home folder:\n\(app.debugDescription)")
        return app
    }

    @MainActor
    func testThePickerSendsFilesButMakesRenamesAndDeletesNothingOnTheMac() throws {
        let app = openPicker()
        // Inside a folder, where a browser that may change the Mac offers to make things; the home folder offers that to nobody.
        app.staticTexts["Projects"].tap()
        let readme = app.staticTexts["README.md"]
        XCTAssertTrue(readme.waitForExistence(timeout: 5), "The folder's listing should replace the list:\n\(app.debugDescription)")
        XCTAssertTrue(app.buttons["Send a file or a folder here"].exists, "The picker should offer to send a file to the Mac:\n\(app.debugDescription)")
        XCTAssertFalse(app.buttons["New file or folder"].exists, "A picker must not make things on the Mac")

        // Counted, since the dock under the sheet has a Delete key of its own.
        let renames = app.buttons.matching(identifier: "Rename").count
        let deletes = app.buttons.matching(identifier: "Delete").count
        readme.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Download"].waitForExistence(timeout: 5), "A held file should offer its download:\n\(app.debugDescription)")
        XCTAssertEqual(app.buttons.matching(identifier: "Rename").count, renames, "A picker must not rename things on the Mac:\n\(app.debugDescription)")
        XCTAssertEqual(app.buttons.matching(identifier: "Delete").count, deletes, "A picker must not delete things on the Mac:\n\(app.debugDescription)")
    }

    @MainActor
    func testATappedFileOpensItsPreviewWhichOffersTheDownload() throws {
        let app = openPicker()
        app.staticTexts["notes.txt"].tap()

        let bar = app.navigationBars["notes.txt"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "A tapped file should open its preview page:\n\(app.debugDescription)")
        let firstLine = app.textViews.containing(NSPredicate(format: "label BEGINSWITH '// notes'")).firstMatch
        XCTAssertTrue(firstLine.waitForExistence(timeout: 5), "The preview should show the file's text:\n\(app.debugDescription)")
        XCTAssertTrue(app.buttons["Download to this device"].waitForExistence(timeout: 5), "The preview should offer the download:\n\(app.debugDescription)")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Downloading'")).firstMatch.exists, "Nothing is downloaded until the preview is asked to")

        bar.buttons["BackButton"].tap()
        XCTAssertTrue(app.navigationBars["Home"].waitForExistence(timeout: 5), "Back should return to the folder the file is in:\n\(app.debugDescription)")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["notes.txt"].waitForNonExistence(timeout: 5), "Done should close the picker")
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

    @MainActor
    func testAPreviewOpenedTwoFoldersDownGoesBackToItsFolderAndUpGoesOneFolderAtATime() throws {
        let app = openPicker()
        app.staticTexts["Projects"].tap()
        let inner = app.staticTexts["orders-service"]
        XCTAssertTrue(inner.waitForExistence(timeout: 5), "The folder's listing should replace the list:\n\(app.debugDescription)")
        inner.tap()
        XCTAssertTrue(app.navigationBars["orders-service"].waitForExistence(timeout: 5), "The bar should name the folder the list moved to:\n\(app.debugDescription)")
        XCTAssertTrue(app.buttons["Back to Projects"].waitForExistence(timeout: 3), "The way up should name the folder above:\n\(app.debugDescription)")
        // A pushed page brings the system's back button; a folder is never one, however deep the list has gone.
        XCTAssertFalse(app.buttons["BackButton"].exists, "Opening folders pushed a page")

        app.staticTexts["README.md"].tap()
        let preview = app.navigationBars["README.md"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5), "A file should open its preview page:\n\(app.debugDescription)")
        preview.buttons["BackButton"].tap()
        XCTAssertTrue(app.navigationBars["orders-service"].waitForExistence(timeout: 5), "The one page under a preview is the folder it was opened in:\n\(app.debugDescription)")

        app.buttons["Back to Projects"].tap()
        XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: 5), "Going up should stop at the folder above:\n\(app.debugDescription)")
        app.buttons["Back to Home"].tap()
        XCTAssertTrue(app.navigationBars["Home"].waitForExistence(timeout: 5), "Going up again should reach home:\n\(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["notes.txt"].waitForExistence(timeout: 5), "Home should list its own folder again:\n\(app.debugDescription)")
        XCTAssertFalse(app.buttons["Back to Home"].exists || app.buttons["BackButton"].exists, "Home is as far back as the picker goes: nothing was left on the stack")
    }
}
