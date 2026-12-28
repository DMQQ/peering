//
//  AgentScreensTests.swift
//  PeeringUITests
//
//  The agent chat's own screens and sheets open, show what they should, and close again: the chat options menu, Changes with its bottom bar, the composer, and the Files tab of the agents hub.
//

import XCTest

final class AgentScreensTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func openChat() -> XCUIApplication {
        let app = SeededAgentChat.launch(scenario: "empty")
        SeededAgentChat.openChat(app)
        XCTAssertTrue(app.buttons["Chat options"].waitForExistence(timeout: 10), "The chat never opened:\n\(app.debugDescription)")
        return app
    }

    @MainActor
    private func chooseFromOptions(_ item: String, in app: XCUIApplication) {
        app.buttons["Chat options"].tap()
        let entry = app.buttons[item]
        XCTAssertTrue(entry.waitForExistence(timeout: 3), "The chat options have no \(item):\n\(app.debugDescription)")
        entry.tap()
    }

    @MainActor
    func testTheUsageSheetOpensAndCloses() throws {
        let app = openChat()
        chooseFromOptions("Usage and limits", in: app)
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5), "The usage sheet has no Done:\n\(app.debugDescription)")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Chat options"].waitForExistence(timeout: 5), "Done did not return to the chat")
    }

    @MainActor
    func testTheSpendingCapSheetOpensAndCloses() throws {
        let app = openChat()
        chooseFromOptions("Spending cap", in: app)
        XCTAssertTrue(app.navigationBars["Spending cap"].waitForExistence(timeout: 5), "The spending cap sheet did not open:\n\(app.debugDescription)")
        let close = app.navigationBars["Spending cap"].buttons.element(boundBy: 0)
        close.tap()
        XCTAssertTrue(app.buttons["Chat options"].waitForExistence(timeout: 5), "The sheet did not close")
    }

    @MainActor
    func testTheWebPreviewSheetOpensAndCloses() throws {
        let app = openChat()
        chooseFromOptions("Web preview", in: app)
        XCTAssertTrue(app.navigationBars["Web preview"].waitForExistence(timeout: 5), "The web preview sheet did not open:\n\(app.debugDescription)")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Chat options"].waitForExistence(timeout: 5), "Done did not return to the chat")
    }

    @MainActor
    func testChangesKeepsSearchAtTheBottomBetweenFiltersAndGitHub() throws {
        let app = openChat()
        chooseFromOptions("Changes", in: app)
        XCTAssertTrue(app.navigationBars["Changes"].waitForExistence(timeout: 5), "Changes did not open:\n\(app.debugDescription)")

        let search = app.textFields["Search files"]
        XCTAssertTrue(search.waitForExistence(timeout: 3), "Changes has no bottom search field:\n\(app.debugDescription)")
        let filters = app.buttons["Filters"]
        XCTAssertTrue(filters.exists, "Changes has no Filters button")
        XCTAssertFalse(app.buttons["Refresh"].exists, "Refresh was removed from Changes")

        let sheetBottom = app.navigationBars["Changes"].frame.maxY
        XCTAssertGreaterThan(search.frame.minY, sheetBottom + 200, "The search field should sit low on the sheet, not under the title")
        XCTAssertLessThan(filters.frame.maxX, search.frame.minX + 1, "Filters should be left of the search field")

        search.tap()
        search.typeText("main")
        XCTAssertEqual(search.value as? String, "main", "The search field did not take text")
        app.buttons["Clear search"].tap()

        XCTAssertTrue(app.buttons["Commit"].exists, "Changes has no Commit button")
        XCTAssertTrue(app.buttons["Close"].exists, "Changes has no Close button")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Chat options"].waitForExistence(timeout: 5), "Close did not return to the chat")
    }

    @MainActor
    func testFiltersOpenFromChangesAndCloseAgain() throws {
        let app = openChat()
        chooseFromOptions("Changes", in: app)
        app.buttons["Filters"].tap()
        XCTAssertTrue(app.navigationBars["Changes"].waitForNonExistence(timeout: 1) || app.buttons["Done"].waitForExistence(timeout: 5), "The filter sheet did not open:\n\(app.debugDescription)")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Filters"].waitForExistence(timeout: 5), "Done should return to Changes")
    }

    @MainActor
    func testAMessageTypedInTheComposerIsSent() throws {
        let app = openChat()
        let field = app.textViews["Message"].exists ? app.textViews["Message"] : app.textFields["Message"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "The chat has no message field:\n\(app.debugDescription)")
        field.tap()
        field.typeText("hello agent")
        let send = app.buttons["Send"]
        XCTAssertTrue(send.waitForExistence(timeout: 3), "Typing should offer Send:\n\(app.debugDescription)")
        send.tap()
        // The pretend Mac never echoes a prompt back, so what a send leaves behind is an empty field and no Send button.
        XCTAssertTrue(send.waitForNonExistence(timeout: 5), "Sending should empty the field:\n\(app.debugDescription)")
    }

    @MainActor
    func testTheFilesTabOfTheHubListsTheMacAndKeepsItsSearchOnTop() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SeededAgentChat.openHub(app)
        SeededAgentChat.openFilesTab(app)
        let listed = app.staticTexts["notes.txt"]
        XCTAssertTrue(listed.waitForExistence(timeout: 10), "Files listed nothing:\n\(app.debugDescription)")
        let search = app.textFields["Search this folder"]
        XCTAssertTrue(search.waitForExistence(timeout: 3), "Files has no search:\n\(app.debugDescription)")
        // The hub's bottom edge belongs to its tab strip, so here the search is under the header and over the list.
        XCTAssertLessThan(search.frame.maxY, app.frame.height * 0.3, "The Files search should sit at the top of the hub's page: \(search.frame)")
        XCTAssertLessThanOrEqual(search.frame.maxY, listed.frame.minY, "The search should be above the files it searches: search \(search.frame), row \(listed.frame)")
        let strip = app.buttons["Files"]
        XCTAssertGreaterThan(strip.frame.minY, search.frame.maxY, "The tab strip, not the search, holds the bottom edge: strip \(strip.frame), search \(search.frame)")
    }

    @MainActor
    func testAChatCardIsOneElementNamedAfterTheChatAndKeepsItsMenu() throws {
        let app = SeededAgentChat.launch(scenario: "working", extraArguments: ["-Peering.agentsGuideSeen", "1"])
        SeededAgentChat.openAgentsHub(app)
        let card = SeededAgentChat.chatCard(app, folder: "orders-service")
        XCTAssertTrue(card.waitForExistence(timeout: 10), "The seeded chat is not listed:\n\(app.debugDescription)")
        XCTAssertEqual(card.label, "Claude Code · orders-service")
        XCTAssertEqual(card.value as? String, "Working")
        XCTAssertEqual(card.descendants(matching: .any).count, 0, "The card still lists what is drawn inside it:\n\(app.debugDescription)")
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'orders-service'")).count, 1, "The chat is named more than once on the page:\n\(app.debugDescription)")

        card.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Rename"].waitForExistence(timeout: 5), "A long press on the card should still open its menu:\n\(app.debugDescription)")
        XCTAssertTrue(app.buttons["New chat here"].exists)
        XCTAssertTrue(app.buttons["End"].exists)
    }

    @MainActor
    func testTheChatSwitcherListsEveryChatAndSwitches() throws {
        let app = SeededAgentChat.launch(scenario: "threeLive")
        SeededAgentChat.openChat(app, folder: "api")
        let switcher = app.buttons.matching(NSPredicate(format: "label ENDSWITH 'chats open'")).firstMatch
        XCTAssertTrue(switcher.waitForExistence(timeout: 10), "No chat count button in the header:\n\(app.debugDescription)")
        switcher.tap()
        XCTAssertTrue(app.staticTexts["Chats"].waitForExistence(timeout: 5), "The switcher did not open:\n\(app.debugDescription)")
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'api'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "No card for the api chat:\n\(app.debugDescription)")
        card.tap()
        XCTAssertTrue(app.buttons["Chat options"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Chats"].waitForNonExistence(timeout: 5), "The grid stayed over the chat:\n\(app.debugDescription)")
    }
}
