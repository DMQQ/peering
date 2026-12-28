//
//  TouchMappingTests.swift
//  PeeringUITests
//
//  A tap on the picture sends the Mac the spot drawn under the finger: unzoomed, zoomed and
//  panned. Real taps through the app against the pretend Mac, whose 2880 × 1800 picture is a
//  seeded grid of flat squares. Upright, the expected spot is read from a screenshot of that grid,
//  so nothing here repeats where the app puts the picture: the trackpad sheet lifts it off the
//  screen's middle, and a zoomed one sits where the sheet and the pill leave it.
//

import XCTest

final class TouchMappingTests: XCTestCase {
    private let mac = CGSize(width: 2880, height: 1800)

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(zoom: Double? = nil, panX: Double = 0, panY: Double = 0) throws -> XCUIApplication {
        var extra = ["-Peering.seedPicture", try GridPicture.file()]
        if let zoom {
            // One "x,y" value: a launch argument that starts with a minus sign is read as the next key, and a negative pan arrived as no pan at all.
            extra += ["-Peering.seedPictureZoom", "\(zoom)", "-Peering.seedPicturePan", "\(panX),\(panY)"]
        }
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: extra)
        SentCommands.openTrackpad(app)
        return app
    }

    @MainActor
    private func shot(of app: XCUIApplication) throws -> GridPicture.Shot {
        try GridPicture.Shot(XCUIScreen.main.screenshot(), screenWidth: app.windows.firstMatch.frame.width)
    }

    /// The picture's frame on the glass, read on the row and column through `point`, once it stands still: a sheet, the status pill or a seeded zoom slides it for a moment.
    @MainActor
    private func pictureFrame(through point: CGPoint, in app: XCUIApplication) throws -> CGRect {
        var last: CGRect?
        for _ in 0..<15 {
            let frame = try shot(of: app).pictureFrame(through: point)
            if let frame, let last, abs(frame.minX - last.minX) < 0.2, abs(frame.minY - last.minY) < 0.2, abs(frame.width - last.width) < 0.2 {
                return frame
            }
            last = frame
        }
        add(XCTAttachment(screenshot: XCUIScreen.main.screenshot()))
        throw GridPicture.Unreadable(what: "The picture never stood still with two of the grid's edges showing on the row and column through \(point)")
    }

    /// The part of the glass that shows the picture, once the picture is drawn `width` points wide.
    @MainActor
    private func visiblePicture(in app: XCUIApplication, drawnWidth: (CGFloat) -> Bool) throws -> CGRect {
        for _ in 0..<15 {
            guard let visible = try shot(of: app).visiblePicture else { continue }
            let frame = try pictureFrame(through: CGPoint(x: visible.midX.rounded(), y: visible.midY.rounded()), in: app)
            if drawnWidth(frame.width) { return visible }
        }
        add(XCTAttachment(screenshot: XCUIScreen.main.screenshot()))
        throw GridPicture.Unreadable(what: "The picture never came up at the size this test starts from")
    }

    @MainActor
    private func visiblePicture(in app: XCUIApplication, zoom: CGFloat) throws -> CGRect {
        let fitted = app.windows.firstMatch.frame.width
        return try visiblePicture(in: app) { abs($0 / fitted - zoom) < zoom * 0.01 }
    }

    /// Taps until a pointer move is sent: the first tap after launch may only fold the status pill away, which sends nothing.
    @MainActor
    private func sentSpot(tapping point: CGPoint, in app: XCUIApplication, beforeEachTap: () throws -> Void = {}) throws -> CGPoint {
        let window = app.windows.firstMatch
        let size = window.frame.size
        let target = window.coordinate(withNormalizedOffset: CGVector(dx: point.x / size.width, dy: point.y / size.height))
        for _ in 0..<3 {
            try beforeEachTap()
            let before = SentCommands.lines(in: app).count
            target.tap()
            let deadline = Date().addingTimeInterval(3)
            while Date() < deadline {
                let lines = SentCommands.lines(in: app)
                if lines.count > before || lines.count == 40, let move = lines.last(where: { $0.hasPrefix("mouseMove ") }), lines.contains("mouseUp left") {
                    let parts = move.split(separator: " ")
                    let x = try XCTUnwrap(Double(parts[1])), y = try XCTUnwrap(Double(parts[2]))
                    return CGPoint(x: x, y: y)
                }
                _ = app.otherElements["debug.sentCommands"].waitForExistence(timeout: 0.2)
            }
        }
        XCTFail("No pointer move was sent for a tap at \(point):\n\(SentCommands.lines(in: app))")
        return .zero
    }

    /// Taps a spot on the glass and holds what was sent against what the screenshot shows drawn there. Returns the spot sent.
    @MainActor
    @discardableResult
    private func assertTap(at point: CGPoint, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) throws -> CGPoint {
        // Read before each tap, the one that sends included: folding the pill away can move a zoomed picture.
        var picture = CGRect.zero
        let sent = try sentSpot(tapping: point, in: app) { picture = try pictureFrame(through: point, in: app) }
        let drawn = CGPoint(x: (point.x - picture.minX) / picture.width, y: (point.y - picture.minY) / picture.height)
        // A tap lands on a whole point and an edge is read to a pixel, so allow a point and a half of the drawn picture.
        XCTAssertEqual(sent.x, drawn.x, accuracy: 1.5 / picture.width, "x for a tap at \(point), with the picture drawn at \(picture)", file: file, line: line)
        XCTAssertEqual(sent.y, drawn.y, accuracy: 1.5 / picture.height, "y for a tap at \(point), with the picture drawn at \(picture)", file: file, line: line)
        return sent
    }

    /// Whole points spread over the picture that shows, clear of its edges: the middle, up and left of it, down and right of it.
    private func spots(in visible: CGRect) -> [CGPoint] {
        [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.2, y: 0.3), CGPoint(x: 0.85, y: 0.75)].map {
            CGPoint(x: (visible.minX + visible.width * $0.x).rounded(), y: (visible.minY + visible.height * $0.y).rounded())
        }
    }

    @MainActor
    func testUnzoomedTapsLandUnderTheFinger() throws {
        let app = try launch()
        let sent = try spots(in: try visiblePicture(in: app, zoom: 1)).map { try assertTap(at: $0, in: app) }
        // Fitted, the whole picture shows, so the middle of what shows is the Mac's whatever sheet is open under it.
        XCTAssertEqual(sent[0].x, 0.5, accuracy: 0.01)
        XCTAssertEqual(sent[0].y, 0.5, accuracy: 0.01)
    }

    @MainActor
    func testZoomedTapsLandWhereThePictureIsDrawn() throws {
        let app = try launch(zoom: 2.5)
        for point in spots(in: try visiblePicture(in: app, zoom: 2.5)) {
            try assertTap(at: point, in: app)
        }
    }

    @MainActor
    func testZoomedAndPannedTapsLandWhereThePictureIsDrawn() throws {
        let app = try launch(zoom: 4, panX: 220, panY: -50)
        for point in spots(in: try visiblePicture(in: app, zoom: 4)) {
            try assertTap(at: point, in: app)
        }
    }

    /// Sideways the picture sits between the rails, off the screen's middle, and a tap still lands under the finger. The insets are
    /// an iPhone 17 Pro's with the camera on the left: 62 of safe area, a 54 wide rail and its gaps.
    @MainActor
    func testSidewaysTapsLandUnderTheFinger() throws {
        let app = try launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        addTeardownBlock { await MainActor.run { XCUIDevice.shared.orientation = .portrait } }
        let window = app.windows.firstMatch
        _ = app.buttons["Paste"].waitForNonExistence(timeout: 5)
        let screen = window.frame.size
        let leading: CGFloat = 62 + 8 + 54 + 8
        let trailing: CGFloat = 8 + 54 + 16
        let picture = CGSize(width: screen.height * mac.width / mac.height, height: screen.height)
        let left = leading + (screen.width - leading - trailing - picture.width) / 2

        for point in [CGPoint(x: screen.width * 0.5, y: screen.height * 0.5), CGPoint(x: screen.width * 0.35, y: screen.height * 0.4), CGPoint(x: screen.width * 0.7, y: screen.height * 0.6)] {
            let sent = try sentSpot(tapping: point, in: app)
            XCTAssertEqual(sent.x, (point.x - left) / picture.width, accuracy: 0.02, "x for a tap at \(point)")
            XCTAssertEqual(sent.y, point.y / picture.height, accuracy: 0.02, "y for a tap at \(point)")
        }
    }

    /// A real pinch, which the app zooms about the fingers' centre: the picture's middle column stays the Mac's, and a tap off centre now reaches a spot nearer the centre than it did unzoomed. Every tap still sends what is drawn under it.
    @MainActor
    func testAPinchZoomBringsOffCentreTapsTowardTheCentre() throws {
        let app = try launch()
        let fitted = try visiblePicture(in: app, zoom: 1)
        let side = CGPoint(x: (fitted.minX + fitted.width * 0.2).rounded(), y: fitted.midY.rounded())
        let unzoomed = try assertTap(at: side, in: app)

        app.windows.firstMatch.pinch(withScale: 2.5, velocity: 2)
        let enlarged = try visiblePicture(in: app) { $0 > fitted.width * 1.5 }
        let centre = try assertTap(at: CGPoint(x: enlarged.midX.rounded(), y: enlarged.midY.rounded()), in: app)
        XCTAssertEqual(centre.x, 0.5, accuracy: 0.03, "The pinch was about the middle of the screen's width, so that column should still send the Mac's")

        let zoomed = try assertTap(at: side, in: app)
        XCTAssertGreaterThan(zoomed.x, unzoomed.x + 0.05, "Zoomed in, the same spot on glass shows a part of the Mac nearer the centre")
        XCTAssertLessThan(zoomed.x, 0.5)
    }
}
