//
//  RemoteKeyLatchTests.swift
//  PeeringUITests
//
//  A modifier latched in the trackpad dock's Shortcuts panel rides on the next key from that panel. The dock
//  once sent its keys with no modifiers, so ⌘ then ← reached the Mac as a bare ←.
//

import XCTest

final class RemoteKeyLatchTests: XCTestCase {
    private static let leftArrow = 123

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The pretend Mac opens on its screen unless asked, whose own dock has a Shortcuts button too: these tests passed there without touching the trackpad's dock.
    @MainActor
    private func launchAskingForTheMode() -> XCUIApplication {
        SeededAgentChat.launch(scenario: "empty", extraArguments: ["-Peering.asksSessionModeOnConnect", "1"])
    }

    @MainActor
    func testALatchedCommandRidesOnADockKey() throws {
        let app = launchAskingForTheMode()
        SentCommands.openTrackpad(app)

        SentCommands.dockButton("Shortcuts", in: app).tap()
        let command = app.buttons["command"]
        XCTAssertTrue(command.waitForExistence(timeout: 5), "The Shortcuts panel has no Command key:\n\(app.debugDescription)")
        command.tap()
        SentCommands.dockButton("Arrows", in: app).tap()
        app.buttons["Left arrow"].tap()

        let sent = SentCommands.lines(in: app)
        XCTAssertTrue(sent.contains("keyDown \(Self.leftArrow) command"), "Sent: \(sent)")
        XCTAssertTrue(sent.contains("keyUp \(Self.leftArrow) command"), "Sent: \(sent)")
    }

    @MainActor
    func testADockKeyWithNothingLatchedGoesBare() throws {
        let app = launchAskingForTheMode()
        SentCommands.openTrackpad(app)

        SentCommands.dockButton("Shortcuts", in: app).tap()
        SentCommands.dockButton("Arrows", in: app).tap()
        app.buttons["Left arrow"].tap()

        let sent = SentCommands.lines(in: app)
        XCTAssertTrue(sent.contains("keyDown \(Self.leftArrow)"), "Sent: \(sent)")
        XCTAssertFalse(sent.contains { $0.hasPrefix("keyDown \(Self.leftArrow) ") }, "No modifier was latched. Sent: \(sent)")
    }
}
