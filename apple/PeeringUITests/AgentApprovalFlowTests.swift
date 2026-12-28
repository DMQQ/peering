//
//  AgentApprovalFlowTests.swift
//  PeeringUITests
//
//  The sheet an agent's ask opens: a multi-question ask walks one question at a time, and a command
//  approval shows the command itself with the CLI's reason beneath it.
//

import XCTest

final class AgentApprovalFlowTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func option(_ label: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["approval.option.\(label)"]
    }

    @MainActor
    func testThreeQuestionsAreAnsweredOneAtATime() throws {
        let app = SeededAgentChat.launch(scenario: "questionAsk")
        SeededAgentChat.openChat(app)

        XCTAssertTrue(app.staticTexts["Question 1 of 3"].waitForExistence(timeout: 10), "The ask should open on its first question.")
        XCTAssertTrue(option("Postgres", in: app).exists)
        XCTAssertFalse(app.buttons["approval.back"].exists, "The first question has nothing to go back to.")

        option("Postgres", in: app).tap()
        XCTAssertTrue(app.staticTexts["Question 2 of 3"].waitForExistence(timeout: 3), "Choosing an option should move to the next question.")
        XCTAssertTrue(option("OAuth", in: app).exists)

        option("OAuth", in: app).tap()
        XCTAssertTrue(app.staticTexts["Question 3 of 3"].waitForExistence(timeout: 3))

        app.buttons["approval.back"].tap()
        XCTAssertTrue(app.staticTexts["Question 2 of 3"].waitForExistence(timeout: 3), "Back should return to the previous question.")

        option("API key", in: app).tap()
        XCTAssertTrue(app.staticTexts["Question 3 of 3"].waitForExistence(timeout: 3))
        option("Fly.io", in: app).tap()

        XCTAssertTrue(
            app.staticTexts["Answered: Postgres, API key, Fly.io"].waitForExistence(timeout: 5),
            "The last pick should send every answer, with the one changed by Back:\n\(app.debugDescription)"
        )
        XCTAssertTrue(
            app.staticTexts["Question 3 of 3"].waitForNonExistence(timeout: 5),
            "The sheet should close after the last pick."
        )
    }

    @MainActor
    func testAllowAndDenyStayInReachAtTheLargestTextSize() throws {
        let app = SeededAgentChat.launch(scenario: "bashAsk", extraArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        SeededAgentChat.openChat(app)

        let allow = app.buttons["Allow"]
        let deny = app.buttons["Deny"]
        XCTAssertTrue(allow.waitForExistence(timeout: 10), "The approval should open:\n\(app.debugDescription)")
        XCTAssertTrue(deny.exists, "The approval has no Deny:\n\(app.debugDescription)")
        // No scrolling first: a request that has to be hunted for at this size goes unanswered.
        XCTAssertTrue(allow.isHittable, "Allow is out of reach at the largest text size: \(allow.frame) on \(app.frame)")
        XCTAssertTrue(deny.isHittable, "Deny is out of reach at the largest text size: \(deny.frame) on \(app.frame)")
        XCTAssertTrue(app.frame.contains(allow.frame), "Allow runs off the screen: \(allow.frame)")
        XCTAssertTrue(app.frame.contains(deny.frame), "Deny runs off the screen: \(deny.frame)")
        XCTAssertFalse(allow.frame.intersects(deny.frame), "Allow and Deny overlap: \(allow.frame), \(deny.frame)")
        // At the default size a button is 46 points high and the command one line of 13 point type.
        XCTAssertGreaterThan(allow.frame.height, 46, "The answers did not grow with the text: \(allow.frame)")
        XCTAssertLessThan(allow.frame.maxY, deny.frame.minY, "At this size the answers stack, the main one first: \(allow.frame), \(deny.frame)")
        let command = app.staticTexts["approval.command"]
        XCTAssertGreaterThan(command.frame.height, 100, "The command did not grow with the text: \(command.frame)")

        allow.tap()
        XCTAssertTrue(app.staticTexts["You allowed this"].waitForExistence(timeout: 5), "Allow at the largest size did not answer:\n\(app.debugDescription)")
    }

    @MainActor
    func testACommandApprovalShowsTheCommandAndThenTheReason() throws {
        let app = SeededAgentChat.launch(scenario: "bashAsk")
        SeededAgentChat.openChat(app)

        let command = app.staticTexts["approval.command"]
        XCTAssertTrue(command.waitForExistence(timeout: 10), "The approval should open.")
        XCTAssertEqual(command.label, "npm test --workspace orders", "The main block should be the command itself, not the reason.")

        let reason = app.staticTexts["approval.reason"]
        XCTAssertTrue(reason.exists, "The CLI's reason should sit beneath the command.")
        XCTAssertEqual(reason.label, "Runs the project's test suite, which writes to the build folder.")
        XCTAssertLessThan(command.frame.minY, reason.frame.minY, "The reason is a caption under the command.")
    }
}
