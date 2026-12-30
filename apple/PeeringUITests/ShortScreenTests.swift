import XCTest

/// Screens whose content is taller than a phone on its side: what does not fit must scroll, not run off an edge or over its neighbour.
final class ShortScreenTests: XCTestCase {
    /// Bonjour off, so a real Mac on the network is never listed.
    private static let noNetworkSearch = ["-Peering.seedConnectState", "noMacs"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    @MainActor
    func testFolderRowsStartUnderTheFiltersInTheSidewaysHub() throws {
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: Self.noNetworkSearch + ["-Peering.hubTab", "files"])
        openSidewaysHub(app)

        let documents = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Documents'")).firstMatch
        XCTAssertTrue(documents.waitForExistence(timeout: 10), "\(app.debugDescription)")
        XCTAssertGreaterThanOrEqual(documents.frame.minY, app.buttons["Today"].frame.maxY, "The first row should start under the filters.")
    }

    @MainActor
    func testEveryAgentInTheLauncherCanBeReachedSideways() throws {
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: Self.noNetworkSearch + ["-Peering.showAllAgents", "1", "-Peering.agentsGuideSeen", "1", "-Peering.hubTab", "agents"])
        openSidewaysHub(app)
        app.buttons["hub-add"].tap()

        let first = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Claude Code'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5), "\(app.debugDescription)")
        let back = app.buttons["Back to the screen"]
        XCTAssertGreaterThanOrEqual(first.frame.minY, back.frame.maxY, "The first agent should start under the bar's buttons.")

        let last = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Aider'")).firstMatch
        let screen = app.windows.firstMatch.frame
        for _ in 0..<4 where !last.isHittable || last.frame.maxY > screen.maxY { first.isHittable ? first.swipeUp() : app.swipeUp() }
        XCTAssertLessThanOrEqual(last.frame.maxY, screen.maxY, "The last agent should scroll into the card.")
        last.tap()
        XCTAssertTrue(last.waitForNonExistence(timeout: 5), "Choosing an agent should put the list away.")
    }

    @MainActor
    func testTheModeChooserScrollsFromItsFirstControlToItsLastModeAtTheLargestText() throws {
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: Self.noNetworkSearch + [
            "-Peering.asksSessionModeOnConnect", "1",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        let remote = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remote'")).firstMatch
        XCTAssertTrue(remote.waitForExistence(timeout: 15), "\(app.debugDescription)")
        let screen = app.windows.firstMatch.frame

        XCTAssertGreaterThanOrEqual(app.switches["Ask every time I connect"].firstMatch.frame.minY, screen.minY, "The first control should not run off the top.")
        XCTAssertGreaterThan(remote.frame.maxY, screen.maxY, "The test needs text large enough to overflow.")
        for _ in 0..<6 where remote.frame.maxY > screen.maxY { app.swipeUp() }
        XCTAssertLessThanOrEqual(remote.frame.maxY, screen.maxY, "The last mode should scroll into view.")
    }

    @MainActor
    private func openSidewaysHub(_ app: XCUIApplication) {
        let terminals = app.buttons["Open Mac terminals"]
        XCTAssertTrue(terminals.waitForExistence(timeout: 15), "\(app.debugDescription)")
        XCUIDevice.shared.orientation = .landscapeLeft
        terminals.tap()
        XCTAssertTrue(app.buttons["Back to the screen"].waitForExistence(timeout: 5), "\(app.debugDescription)")
    }
}
