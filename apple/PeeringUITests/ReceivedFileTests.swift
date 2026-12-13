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

        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "Save did not start a download:\n\(app.debugDescription)")
        XCTAssertFalse(app.buttons["Not now"].exists, "A started download still offered Not now")
        cancel.tap()

        XCTAssertTrue(text(containing: "Demo Mac sent a folder", in: app).waitForExistence(timeout: 5), "Cancelling did not move to the next offer:\n\(app.debugDescription)")
    }
}
