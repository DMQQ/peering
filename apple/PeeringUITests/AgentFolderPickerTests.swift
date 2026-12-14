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
        let chat = app.buttons["Chat with Claude Code"]
        let labels = { app.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | ") }
        if !chat.waitForExistence(timeout: 6) {
            let choose = app.buttons["Choose an agent"]
            XCTAssertTrue(choose.exists, "Neither a chat nor an agent chooser: \(labels())")
            choose.tap()
            let claude = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Claude'")).firstMatch
            XCTAssertTrue(claude.waitForExistence(timeout: 3), "No Claude in the chooser: \(labels())")
            claude.tap()
        }
        XCTAssertTrue(chat.waitForExistence(timeout: 5), "The hub offers no chat with Claude Code: \(labels())")
        chat.tap()
        XCTAssertTrue(app.staticTexts["Documents"].waitForExistence(timeout: 5), "The home folder was not listed:\n\(app.debugDescription)")
        return app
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
