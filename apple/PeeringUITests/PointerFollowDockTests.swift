//
//  PointerFollowDockTests.swift
//  PeeringUITests
//
//  Upright with the trackpad put away, the dock floats over the foot of the picture. A pointer
//  steered down a zoomed picture brings that foot up from under the dock, where it used to go
//  under it and the picture stayed. Real drags against the pretend Mac's seeded grid, with the
//  picture's place read from a screenshot.
//

import XCTest

final class PointerFollowDockTests: XCTestCase {
    /// `ChromeMetrics.dockCollapsedHeight`.
    private static let dockHeight: CGFloat = 70

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The picture's frame on the glass once it stands still, read through the middle of what shows of it.
    @MainActor
    private func settledPicture(in app: XCUIApplication) throws -> CGRect {
        let width = app.windows.firstMatch.frame.width
        var last: CGRect?
        for _ in 0..<20 {
            let shot = try GridPicture.Shot(XCUIScreen.main.screenshot(), screenWidth: width)
            let frame = shot.visiblePicture.flatMap { shot.pictureFrame(through: CGPoint(x: $0.midX.rounded(), y: $0.midY.rounded())) }
            if let frame, let last, abs(frame.minY - last.minY) < 0.2, abs(frame.width - last.width) < 0.2 { return frame }
            last = frame
        }
        add(XCTAttachment(screenshot: XCUIScreen.main.screenshot()))
        throw GridPicture.Unreadable(what: "The picture never stood still where its grid could be read")
    }

    /// The last pointer position sent to the Mac, top to bottom as 0 to 1.
    @MainActor
    private func pointerHeight(in app: XCUIApplication) -> Double? {
        SentCommands.lines(in: app).last { $0.hasPrefix("mouseMove ") }.flatMap { Double($0.split(separator: " ")[2]) }
    }

    @MainActor
    func testAPointerSteeredUnderTheDockBringsThePictureUp() throws {
        // Three times, pushed down a little: the foot is under the dock and still on the glass, so nothing but the dock hides it.
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: [
            "-Peering.seedPicture", try GridPicture.file(), "-Peering.seedPictureZoom", "3", "-Peering.seedPicturePan", "0,30",
            // Or a Mac on this network is found and shown.
            "-Peering.seedConnectState", "noMacs",
        ])
        SentCommands.openTrackpad(app)
        let trackpad = SentCommands.dockButton("Trackpad", in: app)
        XCTAssertTrue(wait { trackpad.isSelected }, "The trackpad sheet did not open by itself:\n\(app.debugDescription)")
        trackpad.tap()
        XCTAssertTrue(wait { !trackpad.isSelected }, "The trackpad sheet did not close")

        let window = app.windows.firstMatch.frame
        // A dock button's frame is its icon and label, somewhere inside the card, so it bounds the card's top from both sides.
        let button = app.buttons["Shortcuts"].firstMatch.frame
        let dockTops = (button.maxY - Self.dockHeight)...button.minY
        let before = try settledPicture(in: app)
        XCTAssertGreaterThan(before.maxY, dockTops.upperBound + 5, "The picture's foot should start under the dock: \(before), dock's top in \(dockTops)")
        XCTAssertLessThanOrEqual(before.maxY, window.height, "The picture's foot should start on the glass: \(before)")

        let origin = app.coordinate(withNormalizedOffset: .zero)
        let high = origin.withOffset(CGVector(dx: window.width / 2, dy: window.height * 0.3))
        let low = origin.withOffset(CGVector(dx: window.width / 2, dy: window.height * 0.6))
        for _ in 0..<8 where (pointerHeight(in: app) ?? 0) < 0.999 {
            high.press(forDuration: 0.05, thenDragTo: low)
        }
        XCTAssertEqual(try XCTUnwrap(pointerHeight(in: app)), 1, accuracy: 0.001, "The pointer never reached the foot of the Mac's screen: \(SentCommands.lines(in: app).suffix(5))")

        let after = try settledPicture(in: app)
        add(XCTAttachment(screenshot: XCUIScreen.main.screenshot()))
        XCTAssertTrue(dockTops.contains(after.maxY), "The picture's foot should stand on the dock's top, in \(dockTops), not at \(after.maxY), having started at \(before.maxY)")
        XCTAssertEqual(after.width, before.width, accuracy: 0.5, "Following the pointer must not change the zoom")
    }
}
