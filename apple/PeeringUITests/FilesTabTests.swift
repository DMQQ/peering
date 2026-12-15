//
//  FilesTabTests.swift
//  PeeringUITests
//
//  The hub's Files tab on the pretend Mac: where it opens and what it lists.
//

import XCTest

final class FilesTabTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFilesTabNamesTheFolderItOpensIn() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SeededAgentChat.openHub(app)

        SeededAgentChat.openFilesTab(app)

        XCTAssertTrue(app.staticTexts["Documents"].waitForExistence(timeout: 5), "The home folder should be listed:\n\(app.debugDescription)")
        snap(app, "2-files-home")
        XCTAssertTrue(app.staticTexts["Home"].exists, "The top bar should name the folder Files opened in:\n\(app.debugDescription)")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'rw'")).firstMatch.exists, "Permission bits are a developer's detail and should not be shown")
        XCTAssertFalse(app.staticTexts[".."].exists, "The way up is the back button at the top, not a terminal's `..` row")
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}

extension FilesTabTests {
    @MainActor
    func testLongLinesScrollSidewaysWhenWrappingIsOff() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SeededAgentChat.openHub(app)
        SeededAgentChat.openFilesTab(app)
        let notes = app.staticTexts["notes.txt"]
        XCTAssertTrue(notes.waitForExistence(timeout: 10), "The file should be listed:\n\(app.debugDescription)")
        notes.tap()

        let text = app.textViews.firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5), "The preview should show the text:\n\(app.debugDescription)")
        snap(app, "3-preview-wrapped")

        let scroll = app.buttons["Scroll long lines"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 3), "The preview should offer to stop wrapping.")
        scroll.tap()
        snap(app, "4-preview-unwrapped")

        let before = text.screenshot().pngRepresentation
        text.swipeLeft()
        snap(app, "5-preview-scrolled-sideways")
        XCTAssertNotEqual(text.screenshot().pngRepresentation, before, "Swiping left should move the text sideways when lines are not wrapped.")
    }
}

extension FilesTabTests {
    @MainActor
    func testOpeningAFolderListsItInPlaceAndOnlyAFilePushesAPage() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SeededAgentChat.openHub(app)
        SeededAgentChat.openFilesTab(app)

        let documents = app.staticTexts["Documents"]
        XCTAssertTrue(documents.waitForExistence(timeout: 10), "The home folder should be listed:\n\(app.debugDescription)")
        documents.tap()

        XCTAssertTrue(app.staticTexts["orders-service"].waitForExistence(timeout: 5), "The folder's own listing should replace the list:\n\(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["Documents"].exists, "The top bar should name the folder it moved to:\n\(app.debugDescription)")
        XCTAssertTrue(app.buttons["Files"].exists, "A folder opens in the hub's own tab: no page should have been pushed over it.")
        snap(app, "6-files-in-place")

        let back = app.buttons["Back to Home"]
        XCTAssertTrue(back.waitForExistence(timeout: 3), "A folder below home should offer a way back at the top:\n\(app.debugDescription)")
        back.tap()
        XCTAssertTrue(app.staticTexts["Documents"].waitForExistence(timeout: 5), "Going back should list the home folder again:\n\(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["Home"].exists, "The top bar should name the folder it came back to.")
        XCTAssertFalse(app.buttons["Back to Home"].exists, "Home is as far up as the browser goes")

        documents.tap()
        let readme = app.staticTexts["README.md"]
        XCTAssertTrue(readme.waitForExistence(timeout: 5))
        readme.tap()
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 5), "A file should open its preview page:\n\(app.debugDescription)")
        XCTAssertFalse(app.buttons["Files"].exists && app.buttons["Files"].isHittable, "The preview is a page of its own over the hub.")
    }

    @MainActor
    func testASearchThatMatchesNothingKeepsTheKeyboardAndHidesTheTabStrip() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SeededAgentChat.openHub(app)
        SeededAgentChat.openFilesTab(app)

        let search = app.textFields["Search this folder"]
        XCTAssertTrue(search.waitForExistence(timeout: 10), "Files should offer its search field:\n\(app.debugDescription)")
        search.tap()
        search.typeText("zzzz")

        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3), "A search with no matches should leave the keyboard where it is")
        XCTAssertFalse(app.buttons["Terminals"].isHittable, "The floating tab strip should give way to the keyboard")
    }
}
