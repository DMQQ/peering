//
//  AgentFolderPickerTests.swift
//  PeeringUITests
//
//  The chat's folder picker lists every folder the person opens, however many times they go in and back.
//

import XCTest

final class AgentFolderPickerTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func openPicker() -> XCUIApplication {
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: ["-Peering.showAllAgents", "1"])
        SeededAgentChat.openAgentsHub(app)
        let add = app.buttons["hub-add"]
        XCTAssertTrue(add.waitForExistence(timeout: 6), "No + in the hub's corner:\n\(app.debugDescription)")
        add.tap()
        let claude = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Claude'")).firstMatch
        if claude.waitForExistence(timeout: 3) { claude.tap() }
        XCTAssertTrue(app.staticTexts["Documents"].waitForExistence(timeout: 5), "The home folder was not listed:\n\(app.debugDescription)")
        return app
    }

    /// Lifting on Claude lists its folders, so the row under the finger is the one that was taken.
    @MainActor
    func testAFingerSlidOverTheAgentsPicksTheOneItLiftsOn() throws {
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: ["-Peering.showAllAgents", "1"])
        SeededAgentChat.openAgentsHub(app)
        let add = app.buttons["hub-add"]
        XCTAssertTrue(add.waitForExistence(timeout: 6), "No + in the hub's corner:\n\(app.debugDescription)")
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let plus = origin.withOffset(CGVector(dx: add.frame.midX, dy: add.frame.midY))
        let claude = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Claude Code'")).element(boundBy: 0)
        let aider = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Aider'")).firstMatch

        plus.press(forDuration: 0.8)
        XCTAssertTrue(aider.waitForExistence(timeout: 3), "A hold on + that did not move should open the list and leave it open.")
        let target = origin.withOffset(CGVector(dx: aider.frame.midX, dy: claude.frame.midY))
        aider.press(forDuration: 0.1, thenDragTo: claude)
        XCTAssertTrue(app.staticTexts["Documents"].waitForExistence(timeout: 5), "A slide from one row to another did not pick the second:\n\(app.debugDescription)")

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5), "\(app.debugDescription)")
        plus.press(forDuration: 0.8, thenDragTo: target)
        XCTAssertTrue(app.staticTexts["Documents"].waitForExistence(timeout: 5), "A hold on + slid to an agent did not pick it:\n\(app.debugDescription)")
    }

    @MainActor
    func testEveryFolderOpenedShowsItsContentsAndItsOwnName() throws {
        let app = openPicker()
        for round in 1...8 {
            app.staticTexts["Projects"].tap()
            XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: 3), "Round \(round): Projects opened under the wrong title: \(screen(app))")
            XCTAssertTrue(app.staticTexts["alpha"].waitForExistence(timeout: 3), "Round \(round): Projects showed no folders: \(screen(app))")
            app.staticTexts["alpha"].tap()
            XCTAssertTrue(app.navigationBars["alpha"].waitForExistence(timeout: 3), "Round \(round): alpha opened under the wrong title: \(screen(app))")
            XCTAssertTrue(app.staticTexts["beta"].waitForExistence(timeout: 3), "Round \(round): alpha showed no folders: \(screen(app))")
            app.staticTexts[".."].tap()
            XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: 3), "Round \(round): up from alpha did not reach Projects: \(screen(app))")
            XCTAssertTrue(app.staticTexts["gamma"].waitForExistence(timeout: 3), "Round \(round): Projects was blank after going up: \(screen(app))")
            app.staticTexts[".."].tap()
            XCTAssertTrue(app.staticTexts["Documents"].waitForExistence(timeout: 3), "Round \(round): up from Projects lost the home listing: \(screen(app))")
        }
    }

    @MainActor
    private func screen(_ app: XCUIApplication) -> String {
        "titles \(app.navigationBars.allElementsBoundByIndex.map(\.identifier)), texts \(app.staticTexts.allElementsBoundByIndex.map(\.label).prefix(12))"
    }
}
