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

        let wheel = try railWheel(in: app)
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
        _ = try railWheel(in: app)

        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.7))
        start.press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7)))
        // The stick leaves three seconds after it was last used, and a wait on an element or a read of the log takes one. So the buttons are found and pressed at once, and the log is read when the clicks are done.
        var right: XCUIElement?
        XCTAssertTrue(wait(2) { right = reachable(app.buttons.matching(identifier: "Right click")); return right != nil }, "No click buttons to reach beside the stick:\n\(app.debugDescription)")
        let rightButton = try XCTUnwrap(right)
        XCTAssertNotNil(reachable(app.buttons.matching(identifier: "Left click")), "The left button cannot be reached:\n\(app.debugDescription)")
        XCTAssertGreaterThan(rightButton.frame.midX, window.frame.midX, "The buttons are not across from the stick: \(rightButton.frame)")
        rightButton.press(forDuration: 1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "stick"
        shot.lifetime = .keepAlways
        add(shot)
        start.tap()

        var lines: [String] = []
        XCTAssertTrue(wait { lines = SentCommands.lines(in: app); return lines.contains("mouseUp left") }, "The tap on the stick did not click: \(lines)")
        XCTAssertTrue(lines.contains("mouseDown right") && lines.contains("mouseUp right"), "Right click did nothing: \(lines)")
        let firstLeft = try XCTUnwrap(lines.firstIndex(of: "mouseDown left"), "The tap on the stick did not click: \(lines)")
        let firstRight = try XCTUnwrap(lines.firstIndex(of: "mouseDown right"))
        XCTAssertGreaterThan(firstLeft, firstRight, "The drag pressed the button before anything was clicked: \(lines)")
    }

    /// The rail's wheel, once the screen has turned.
    @MainActor
    private func railWheel(in app: XCUIApplication) throws -> XCUIElement {
        let wheels = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Scroll the Mac'"))
        var wheel: XCUIElement?
        XCTAssertTrue(wait(10) { wheel = reachable(wheels); return wheel != nil }, "No wheel to reach in landscape:\n\(app.debugDescription)")
        return try XCTUnwrap(wheel)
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
