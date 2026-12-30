import XCTest

/// The one Arrows button that stands in for four keys, in the docks and key rows that share it.
final class ArrowPadTests: XCTestCase {
    private static let upArrow = 126

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    @MainActor
    func testTheScreensDockSendsAnArrowFromItsPad() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SentCommands.dockButton("Arrows", in: app).tap()
        pressUpTwice(in: app)
        app.buttons["Arrows"].tap()
        XCTAssertTrue(app.buttons["Up arrow"].waitForNonExistence(timeout: 3), "The pad stayed up")
    }

    @MainActor
    func testTheKeyboardBarSendsAnArrowFromItsPad() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SentCommands.dockButton("Keyboard", in: app).tap()
        let arrows = app.buttons["Arrows"]
        XCTAssertTrue(arrows.waitForExistence(timeout: 5), "The keyboard bar has no Arrows:\n\(app.debugDescription)")
        for _ in 0..<3 where !arrows.isHittable { app.buttons["Esc"].swipeLeft() }
        arrows.tap()
        pressUpTwice(in: app)
    }

    @MainActor
    func testTheRailSendsAnArrowFromItsPadSideways() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        XCTAssertTrue(SentCommands.dockButton("Arrows", in: app).exists)
        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        XCTAssertTrue(wait { window.frame.width > window.frame.height }, "The app did not turn")
        let arrows = app.buttons["Arrows"]
        XCTAssertTrue(arrows.waitForExistence(timeout: 10), "The rail has no Arrows:\n\(app.debugDescription)")
        for _ in 0..<4 where !arrows.isHittable {
            // A slow drag: a swipe that starts on a rail button can press it.
            let start = app.buttons["Shortcuts"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -120)))
        }
        arrows.tap()
        pressUpTwice(in: app)
    }

    /// Twice, since the pad has to stay up after the first.
    @MainActor
    private func pressUpTwice(in app: XCUIApplication) {
        let up = app.buttons["Up arrow"]
        XCTAssertTrue(up.waitForExistence(timeout: 3), "No pad opened:\n\(app.debugDescription)")
        up.tap()
        up.tap()
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        let presses = SentCommands.lines(in: app).filter { $0.hasPrefix("keyDown \(Self.upArrow)") }
        XCTAssertEqual(presses.count, 2, "Sent: \(SentCommands.lines(in: app))")
    }
}
