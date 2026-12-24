//
//  ScreenWalkthroughTests.swift
//  PeeringUITests
//
//  The screen's first-run walkthrough runs its five tips upright and sideways, against the pretend Mac.
//

import XCTest

final class ScreenWalkthroughTests: XCTestCase {
    private let titles = ["Pointer and clicks", "Joystick and mouse", "Zoom and scroll", "Dock and apps", "Keyboard and trackpad"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    @MainActor
    func testFiveTipsUpright() throws {
        walk(.portrait, name: "walk-up")
    }

    @MainActor
    func testFiveTipsSideways() throws {
        walk(.landscapeLeft, name: "walk-side")
    }

    @MainActor
    private func walk(_ orientation: UIDeviceOrientation, name: String) {
        XCUIDevice.shared.orientation = orientation
        // Later arguments win, so this one puts the walkthrough back.
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: ["-Peering.hasSeenScreenWalkthrough", "0"])
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remote'")).firstMatch
        if tile.waitForExistence(timeout: 10) { tile.tap() }
        for (index, title) in titles.enumerated() {
            let heading = app.staticTexts[title]
            XCTAssertTrue(heading.waitForExistence(timeout: 10), "Tip \(index + 1) should be \(title):\n\(app.debugDescription)")
            _ = app.otherElements["debug.settle"].waitForExistence(timeout: 1)
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "\(name)\(index + 1)"
            shot.lifetime = .keepAlways
            add(shot)
            let next = app.buttons[index == titles.count - 1 ? "Done" : "Next"]
            XCTAssertTrue(next.waitForExistence(timeout: 3), "Tip \(index + 1) has no way on:\n\(app.debugDescription)")
            next.tap()
        }
        XCTAssertTrue(app.buttons["Skip"].waitForNonExistence(timeout: 4), "The walkthrough stayed up")
    }
}
