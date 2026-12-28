//
//  ReceivedFileTests.swift
//  PeeringUITests
//
//  Files the Mac sends appear as a card, one at a time, oldest first, and nothing is fetched
//  until Save. The pretend Mac offers a file and then a folder (`-Peering.seedFileOffers`).
//

import XCTest

final class ReceivedFileTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        SeededAgentChat.launch(scenario: "empty", extraArguments: ["-Peering.seedFileOffers", "1"])
    }

    @MainActor
    private func text(containing fragment: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
    }

    @MainActor
    func testTheFileIsShownFirstThenTheFolderAfterNotNow() throws {
        let app = launch()
        XCTAssertTrue(text(containing: "Demo Mac sent a file", in: app).waitForExistence(timeout: 15), "No card for the offered file:\n\(app.debugDescription)")
        XCTAssertTrue(text(containing: "report.pdf", in: app).exists)

        app.buttons["Not now"].tap()
        XCTAssertTrue(text(containing: "Demo Mac sent a folder", in: app).waitForExistence(timeout: 5), "The folder did not follow:\n\(app.debugDescription)")
        XCTAssertTrue(text(containing: "zipped when you save it", in: app).exists, "A folder has no size until it is zipped")

        app.buttons["Not now"].tap()
        XCTAssertTrue(app.otherElements["receivedFile.card"].waitForNonExistence(timeout: 5), "The card stayed after the last offer was declined")
    }

    @MainActor
    func testSaveStartsTheDownloadAndCancelMovesOn() throws {
        let app = launch()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 15), "No Save on the offered file:\n\(app.debugDescription)")
        app.buttons["Save"].tap()

        // The card's own Cancel: the transfer toast has one too, for downloads no card reports.
        let cancel = app.buttons["receivedFile.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "Save did not start a download:\n\(app.debugDescription)")
        XCTAssertEqual(cancel.label, "Cancel")
        XCTAssertFalse(app.buttons["Not now"].exists, "A started download still offered Not now")
        XCTAssertFalse(app.buttons["transferToast.cancel"].exists, "The toast repeated the download its card already reports:\n\(app.debugDescription)")
        cancel.tap()

        XCTAssertTrue(text(containing: "Demo Mac sent a folder", in: app).waitForExistence(timeout: 5), "Cancelling did not move to the next offer:\n\(app.debugDescription)")
    }

    @MainActor
    func testTheCardSitsUnderTheHubsBar() throws {
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: ["-Peering.seedFileOffers", "1", "-Peering.agentsGuideSeen", "1"])
        SeededAgentChat.openAgentsHub(app)
        let help = app.navigationBars.buttons["How this page works"]
        XCTAssertTrue(help.waitForExistence(timeout: 10), "The hub's bar has no help button:\n\(app.debugDescription)")
        let back = app.navigationBars.buttons.firstMatch
        let card = app.otherElements["receivedFile.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5), "No card over the hub:\n\(app.debugDescription)")

        XCTAssertTrue(wait { card.frame.minY >= max(help.frame.maxY, back.frame.maxY) }, "The card lies over the bar's buttons: card \(card.frame), back \(back.frame), help \(help.frame)")
    }

    @MainActor
    func testTheCardKeepsClearOfTheImmersiveButton() throws {
        let app = launch()
        SentCommands.openTrackpad(app)
        app.staticTexts["Demo Mac"].firstMatch.tap()
        let immersive = app.buttons["Immersive"]
        XCTAssertTrue(immersive.waitForExistence(timeout: 5), "The status card has no Immersive tile:\n\(app.debugDescription)")
        immersive.tap()

        let escape = app.buttons["Show the controls"]
        XCTAssertTrue(escape.waitForExistence(timeout: 5), "Immersive did not start:\n\(app.debugDescription)")
        let card = app.otherElements["receivedFile.card"]
        XCTAssertTrue(wait { card.exists && !card.frame.intersects(escape.frame) }, "The card lies over the way out of immersive: card \(card.frame), button \(escape.frame)")

        escape.tap()
        let pill = app.staticTexts["Demo Mac"].firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "The status bar did not come back:\n\(app.debugDescription)")
        XCTAssertTrue(wait { card.frame.minY >= pill.frame.maxY }, "Back from immersive the card lies over the status bar: card \(card.frame), bar text \(pill.frame)")
    }
}
