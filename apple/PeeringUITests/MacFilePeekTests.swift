//
//  MacFilePeekTests.swift
//  PeeringUITests
//
//  A long press on a Mac file in Files shows what is in it above the menu; a folder shows only
//  the menu.
//

import XCTest

final class MacFilePeekTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func openFiles() -> XCUIApplication {
        let app = SeededAgentChat.launch(scenario: "empty")
        SeededAgentChat.openHub(app)
        app.buttons["Files"].tap()
        XCTAssertTrue(app.staticTexts["notes.txt"].waitForExistence(timeout: 10), "The home folder should be listed:\n\(app.debugDescription)")
        return app
    }

    @MainActor
    func testALongPressedFileShowsItsTextAboveTheMenu() throws {
        let app = openFiles()
        app.staticTexts["notes.txt"].press(forDuration: 1.2)

        XCTAssertTrue(app.buttons["Download"].waitForExistence(timeout: 5), "The menu should still be offered:\n\(app.debugDescription)")
        let peek = app.descendants(matching: .any)["macFilePeek"]
        XCTAssertTrue(peek.waitForExistence(timeout: 5), "A file should be peeked:\n\(app.debugDescription)")
        let firstLine = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH '// notes'")).firstMatch
        XCTAssertTrue(firstLine.waitForExistence(timeout: 5), "The peek should show the file's first lines:\n\(app.debugDescription)")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "peek-notes"
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testALongPressedFolderShowsOnlyTheMenu() throws {
        let app = openFiles()
        app.staticTexts["Documents"].press(forDuration: 1.2)

        XCTAssertTrue(app.buttons["Download as zip"].waitForExistence(timeout: 5), "The folder's menu should be offered:\n\(app.debugDescription)")
        XCTAssertFalse(app.descendants(matching: .any)["macFilePeek"].exists, "A folder has nothing to peek at")
    }
}
