//
//  LandscapeRailTests.swift
//  PeeringUITests
//
//  The landscape rails end above the screen's bottom edge, against the pretend Mac.
//

import XCTest

final class LandscapeRailTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    @MainActor
    func testTheWheelStaysOnTheScreenInLandscape() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SentCommands.openTrackpad(app)
        XCUIDevice.shared.orientation = .landscapeLeft

        let wheel = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Scroll the Mac'")).firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 10), "No wheel in landscape:\n\(app.debugDescription)")
        _ = app.otherElements["debug.settle"].waitForExistence(timeout: 1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "landscape"
        shot.lifetime = .keepAlways
        add(shot)

        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(window.width, window.height, "The app did not turn")
        // Below the rim sit the down chevron and the wheel's padding, then the screen margin.
        XCTAssertLessThan(wheel.frame.maxY, window.maxY - 40, "The wheel runs off the bottom: \(wheel.frame) in \(window)")
        // The sensor housing is on the left this way up, so the right rail sits at the edge.
        XCTAssertGreaterThan(wheel.frame.maxX, window.maxX - 20, "The right rail is still inset: \(wheel.frame) in \(window)")
    }

    @MainActor
    func testATapOnTheStickClicksAfterADrag() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SentCommands.openTrackpad(app)
        XCUIDevice.shared.orientation = .landscapeLeft
        let wheel = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Scroll the Mac'")).firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 10), "No wheel in landscape:\n\(app.debugDescription)")

        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.7))
        start.press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7)))
        let afterDrag = SentCommands.lines(in: app)
        XCTAssertFalse(afterDrag.contains("mouseDown left"), "A drag pressed the button: \(afterDrag)")
        let right = app.buttons["Right click"]
        XCTAssertTrue(right.waitForExistence(timeout: 2), "No click buttons beside the stick:\n\(app.debugDescription)")
        XCTAssertTrue(app.buttons["Left click"].isHittable && right.isHittable, "The click buttons cannot be reached: \(right.frame)")
        XCTAssertGreaterThan(right.frame.midX, window.frame.midX, "The buttons are not across from the stick: \(right.frame)")
        // Pressed first: the stick is only up for a few seconds, and a screenshot spends them.
        right.press(forDuration: 1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "stick"
        shot.lifetime = .keepAlways
        add(shot)
        start.tap()
        _ = app.otherElements["debug.settle"].waitForExistence(timeout: 1)

        let lines = SentCommands.lines(in: app)
        XCTAssertTrue(lines.contains("mouseDown right") && lines.contains("mouseUp right"), "Right click did nothing: \(lines)")
        XCTAssertTrue(lines.contains("mouseDown left") && lines.contains("mouseUp left"), "The tap on the stick did not click: \(lines)")
    }
}

final class TrackpadDismissTests: XCTestCase {
    @MainActor
    func testTheTrackpadButtonPutsTheTrackpadAwayAndBringsItBack() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SentCommands.openTrackpad(app)
        let pad = app.buttons["Paste"]
        XCTAssertTrue(pad.waitForExistence(timeout: 10), "The trackpad never showed:\n\(app.debugDescription)")

        let button = SentCommands.dockButton("Trackpad", in: app)
        button.tap()
        XCTAssertTrue(pad.waitForNonExistence(timeout: 5), "The trackpad stayed up")
        button.tap()
        XCTAssertTrue(pad.waitForExistence(timeout: 5), "The trackpad did not come back")
    }
}
