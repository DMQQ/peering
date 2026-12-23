//
//  TouchMappingTests.swift
//  PeeringUITests
//
//  A tap on the picture sends the Mac the spot drawn under the finger: unzoomed, zoomed and
//  panned. Real taps through the app against the pretend Mac, whose 2880 × 1800 screen is
//  letterboxed on a portrait phone; the expected spot is worked out here from the screen's
//  geometry, independently of the app's own mapping.
//

import XCTest

final class TouchMappingTests: XCTestCase {
    private let mac = CGSize(width: 2880, height: 1800)

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(zoom: Double? = nil, panX: Double = 0, panY: Double = 0) -> XCUIApplication {
        var extra: [String] = []
        if let zoom {
            // One "x,y" value: a launch argument that starts with a minus sign is read as the next key, and a negative pan arrived as no pan at all.
            extra = ["-Peering.seedPictureZoom", "\(zoom)", "-Peering.seedPicturePan", "\(panX),\(panY)"]
        }
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: extra)
        SentCommands.openTrackpad(app)
        return app
    }

    /// The spot on the Mac, 0…1 each way, that the picture shows at `point` on screen.
    private func expectedSpot(at point: CGPoint, canvas: CGSize, zoom: CGFloat, pan: CGSize) -> CGPoint {
        let scale = min(canvas.width / mac.width, canvas.height / mac.height)
        let picture = CGSize(width: mac.width * scale, height: mac.height * scale)
        let origin = CGPoint(x: (canvas.width - picture.width) / 2, y: (canvas.height - picture.height) / 2)
        let centre = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        let unzoomed = CGPoint(x: (point.x - centre.x - pan.width) / zoom + centre.x, y: (point.y - centre.y - pan.height) / zoom + centre.y)
        return CGPoint(x: (unzoomed.x - origin.x) / picture.width, y: (unzoomed.y - origin.y) / picture.height)
    }

    /// Taps until a pointer move is sent: the first tap after launch may only fold the status pill away, which sends nothing.
    @MainActor
    private func sentSpot(tapping point: CGPoint, in app: XCUIApplication) throws -> CGPoint {
        let window = app.windows.firstMatch
        let size = window.frame.size
        let target = window.coordinate(withNormalizedOffset: CGVector(dx: point.x / size.width, dy: point.y / size.height))
        for _ in 0..<3 {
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

    @MainActor
    private func assertTap(at point: CGPoint, in app: XCUIApplication, zoom: CGFloat, pan: CGSize, file: StaticString = #filePath, line: UInt = #line) throws {
        let canvas = app.windows.firstMatch.frame.size
        let wanted = expectedSpot(at: point, canvas: canvas, zoom: zoom, pan: pan)
        let sent = try sentSpot(tapping: point, in: app)
        // A tap lands on a whole point, so allow a point and a half of the drawn picture.
        let slack = 1.5 / (canvas.width * zoom)
        XCTAssertEqual(sent.x, wanted.x, accuracy: slack, "x for a tap at \(point), zoom \(zoom), pan \(pan)", file: file, line: line)
        XCTAssertEqual(sent.y, wanted.y, accuracy: slack * 1.6, "y for a tap at \(point), zoom \(zoom), pan \(pan)", file: file, line: line)
    }

    @MainActor
    func testUnzoomedTapsLandUnderTheFinger() throws {
        let app = launch()
        let canvas = app.windows.firstMatch.frame.size
        let middle = canvas.height / 2
        for point in [CGPoint(x: canvas.width * 0.5, y: middle), CGPoint(x: canvas.width * 0.2, y: middle - 60), CGPoint(x: canvas.width * 0.85, y: middle + 70)] {
            try assertTap(at: point, in: app, zoom: 1, pan: .zero)
        }
    }

    @MainActor
    func testZoomedTapsLandWhereThePictureIsDrawn() throws {
        let app = launch(zoom: 2.5)
        let canvas = app.windows.firstMatch.frame.size
        let middle = canvas.height / 2
        for point in [CGPoint(x: canvas.width * 0.5, y: middle), CGPoint(x: canvas.width * 0.15, y: middle - 150), CGPoint(x: canvas.width * 0.9, y: middle + 160)] {
            try assertTap(at: point, in: app, zoom: 2.5, pan: .zero)
        }
    }

    @MainActor
    func testZoomedAndPannedTapsLandWhereThePictureIsDrawn() throws {
        let app = launch(zoom: 4, panX: 220, panY: -50)
        let canvas = app.windows.firstMatch.frame.size
        let middle = canvas.height / 2
        let pan = CGSize(width: 220, height: -50)
        for point in [CGPoint(x: canvas.width * 0.5, y: middle), CGPoint(x: canvas.width * 0.1, y: middle - 120), CGPoint(x: canvas.width * 0.8, y: middle + 180)] {
            try assertTap(at: point, in: app, zoom: 4, pan: pan)
        }
    }

    /// Sideways the picture sits between the rails, off the screen's middle, and a tap still lands under the finger. The insets are
    /// an iPhone 17 Pro's with the camera on the left: 62 of safe area, a 54 wide rail and its gaps.
    @MainActor
    func testSidewaysTapsLandUnderTheFinger() throws {
        let app = launch()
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

    /// A real pinch, which the app zooms about the fingers' centre: the screen's centre still sends the Mac's, and a tap off centre now reaches a spot nearer the centre than it did unzoomed.
    @MainActor
    func testAPinchZoomBringsOffCentreTapsTowardTheCentre() throws {
        let app = launch()
        let canvas = app.windows.firstMatch.frame.size
        let side = CGPoint(x: canvas.width * 0.2, y: canvas.height / 2)
        let unzoomed = try sentSpot(tapping: side, in: app)

        app.windows.firstMatch.pinch(withScale: 2.5, velocity: 2)
        let centre = try sentSpot(tapping: CGPoint(x: canvas.width / 2, y: canvas.height / 2), in: app)
        XCTAssertEqual(centre.x, 0.5, accuracy: 0.03, "The pinch was about the centre, so the centre should still send the Mac's centre")
        XCTAssertEqual(centre.y, 0.5, accuracy: 0.05)

        let zoomed = try sentSpot(tapping: side, in: app)
        XCTAssertGreaterThan(zoomed.x, unzoomed.x + 0.05, "Zoomed in, the same spot on glass shows a part of the Mac nearer the centre")
        XCTAssertLessThan(zoomed.x, 0.5)
    }
}
