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

    /// A dock button, revealing the rest of the dock first when it is folded away.
    @MainActor
    static func dockButton(_ label: String, in app: XCUIApplication) -> XCUIElement {
        let button = app.buttons[label]
        if !button.waitForExistence(timeout: 3) || !button.isHittable {
            let more = app.buttons["Show the other controls"]
            if more.exists { more.tap() }
        }
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No dock button named \(label):\n\(app.debugDescription)")
        return button
    }
}
