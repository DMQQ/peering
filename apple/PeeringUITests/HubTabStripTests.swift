import XCTest

final class HubTabStripTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func selectedTab(_ app: XCUIApplication) -> String {
        for name in ["Agents", "Terminals", "Files"] {
            let tab = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            if tab.exists, tab.isSelected { return name }
        }
        return "none"
    }

    private func settled(_ app: XCUIApplication, on name: String) -> Bool {
        var seen: [String] = []
        for _ in 0..<8 {
            seen.append(selectedTab(app))
            usleep(120_000)
        }
        return seen.allSatisfy { $0 == name }
    }

    @MainActor
    func testADragStartedOnTheSelectedTabReachesAgentsAndStaysThere() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SeededAgentChat.openAgentsHub(app)
        SeededAgentChat.openFilesTab(app)
        XCTAssertEqual(selectedTab(app), "Files")
        let selected = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Files'")).firstMatch
        selected.swipeRight()
        XCTAssertTrue(settled(app, on: "Terminals"), "A swipe right from Files should end one tab over, on the middle tab, and stay")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Terminals'")).firstMatch.swipeRight()
        XCTAssertTrue(settled(app, on: "Agents"), "A second swipe right should reach Agents and stay")
    }
}
