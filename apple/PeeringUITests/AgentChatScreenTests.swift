//
//  AgentChatScreenTests.swift
//  PeeringUITests
//
//  What an open agent chat shows: the model picker's names, behind the header's Chat options.
//

import XCTest

final class AgentChatScreenTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTheModelPickerListsExactModelNames() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SeededAgentChat.openChat(app)

        // The model is chosen behind the header's menu, not from a chip over the composer.
        let options = app.buttons["Chat options"]
        XCTAssertTrue(options.waitForExistence(timeout: 10), "The chat's header has no options menu:\n\(app.debugDescription)")
        XCTAssertFalse(app.buttons["chat.modelMenu"].exists, "The model picker should be inside Chat options, not on the chat itself.")
        options.tap()

        let picker = app.buttons["chat.modelMenu"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5), "Chat options should offer a model picker:\n\(app.debugDescription)")
        XCTAssertEqual(picker.label, "opus-5.5", "The picker's row should name the chat's model.")
        picker.tap()

        for name in ["Default", "fable-5.1", "opus-5.5", "sonnet-5.5", "haiku-4.5", "Custom…"] {
            XCTAssertTrue(app.buttons[name].firstMatch.waitForExistence(timeout: 3), "The picker should list \(name):\n\(app.debugDescription)")
        }
        for alias in ["sonnet", "opus", "haiku", "fable"] {
            XCTAssertFalse(app.buttons[alias].exists, "The picker should not list the bare alias \(alias).")
        }
    }
}
