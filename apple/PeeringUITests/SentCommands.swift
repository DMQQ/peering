//
//  SentCommands.swift
//  PeeringUITests
//
//  Reads what the phone sent the pretend Mac, from the DEBUG-only log the app exposes as one
//  accessibility element (`SentCommandLog`). A line reads `keyDown 123 command`.
//

import XCTest

enum SentCommands {
    @MainActor
    static func lines(in app: XCUIApplication) -> [String] {
        let log = app.otherElements["debug.sentCommands"]
        guard log.waitForExistence(timeout: 5) else {
            XCTFail("The sent-command log is not on screen; is the pretend Mac seeded?")
            return []
        }
        return log.label.split(separator: "\n").map(String.init)
    }

    /// The trackpad dock: through the mode chooser when the connection asks for a mode, or already on screen when it opens on one.
    @MainActor
    static func openTrackpad(_ app: XCUIApplication) {
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remote'")).firstMatch
        let dock = app.buttons["Shortcuts"]
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline, !tile.exists, !dock.exists {
            _ = dock.waitForExistence(timeout: 1)
        }
        if tile.exists { tile.tap() }
        XCTAssertTrue(dock.waitForExistence(timeout: 5), "Neither the mode chooser nor the dock showed:\n\(app.debugDescription)")
    }

    /// A dock button, paging the dock sideways until it is on screen: the dock is one row of sheets, and only the sheet showing is built.
    @MainActor
    static func dockButton(_ label: String, in app: XCUIApplication) -> XCUIElement {
        let button = app.buttons[label]
        let window = app.windows.firstMatch.frame
        // Any button of the first sheet says where the dock's row is.
        let row = app.buttons["Shortcuts"].firstMatch.exists ? app.buttons["Shortcuts"].firstMatch.frame.midY : window.height * 0.93
        for _ in 0..<4 where !(button.waitForExistence(timeout: 1) && button.isHittable) {
            let origin = app.coordinate(withNormalizedOffset: .zero)
            origin.withOffset(CGVector(dx: window.width * 0.8, dy: row))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: window.width * 0.2, dy: row)))
        }
        XCTAssertTrue(button.exists && button.isHittable, "No dock button named \(label):\n\(app.debugDescription)")
        return button
    }
}
