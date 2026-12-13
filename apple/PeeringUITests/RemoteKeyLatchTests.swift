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

    @MainActor
    func testALatchedCommandRidesOnADockKey() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SentCommands.openTrackpad(app)

        SentCommands.dockButton("Shortcuts", in: app).tap()
        let command = app.buttons["command"]
        XCTAssertTrue(command.waitForExistence(timeout: 5), "The Shortcuts panel has no Command key:\n\(app.debugDescription)")
        command.tap()
        SentCommands.dockButton("Left arrow", in: app).tap()

        let sent = SentCommands.lines(in: app)
        XCTAssertTrue(sent.contains("keyDown \(Self.leftArrow) command"), "Sent: \(sent)")
        XCTAssertTrue(sent.contains("keyUp \(Self.leftArrow) command"), "Sent: \(sent)")
    }

    @MainActor
    func testADockKeyWithNothingLatchedGoesBare() throws {
        let app = SeededAgentChat.launch(scenario: "empty")
        SentCommands.openTrackpad(app)

        SentCommands.dockButton("Shortcuts", in: app).tap()
        SentCommands.dockButton("Left arrow", in: app).tap()

        let sent = SentCommands.lines(in: app)
        XCTAssertTrue(sent.contains("keyDown \(Self.leftArrow)"), "Sent: \(sent)")
        XCTAssertFalse(sent.contains { $0.hasPrefix("keyDown \(Self.leftArrow) ") }, "No modifier was latched. Sent: \(sent)")
    }
}
