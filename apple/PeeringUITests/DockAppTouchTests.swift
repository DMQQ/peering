//
//  DockAppTouchTests.swift
//  PeeringUITests
//
//  A finger on an app in the landscape rail or the portrait dock: a drag scrolls the dock and opens
//  nothing, a tap opens the app, and a hold opens its windows card, whose rows the same finger can
//  slide onto. Against the pretend Mac with fourteen running apps (`-Peering.seedRailApps`).
//

import XCTest

final class DockAppTouchTests: XCTestCase {
    private static let appCount = 14

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    @MainActor
    private func launch(landscape: Bool) -> XCUIApplication {
        let app = SeededAgentChat.launch(scenario: "empty", extraArguments: ["-Peering.seedRailApps", "\(Self.appCount)", "-Peering.seedMacName", "Studio"])
        SentCommands.openTrackpad(app)
        if landscape {
            XCUIDevice.shared.orientation = .landscapeLeft
            let window = app.windows.firstMatch
            XCTAssertTrue(wait { window.frame.width > window.frame.height }, "The app did not turn")
        }
        XCTAssertTrue(wait(10) { isReachable(app.buttons["App 1"]) }, "The dock lists no apps:\n\(app.debugDescription)")
        return app
    }

    @MainActor
    private func sent(_ app: XCUIApplication, _ command: String, app bundle: String? = nil) -> Bool {
        SentCommands.lines(in: app).contains { $0.contains(command) && (bundle.map($0.contains) ?? true) }
    }

    @MainActor
    private func middle(of element: XCUIElement, in app: XCUIApplication) -> XCUICoordinate {
        let frame = element.frame
        return app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY))
    }

    @MainActor
    func testADragFromAnIconScrollsTheLandscapeRailAndOpensNothing() throws {
        let app = launch(landscape: true)
        let first = app.buttons["App 1"]
        let last = app.buttons["App \(Self.appCount)"]
        XCTAssertFalse(isReachable(last), "The seeded apps should overflow the rail, or there is nothing to scroll")
        // Fixed places in the rail, each with an icon under it wherever the rail has scrolled to.
        let high = middle(of: first, in: app)
        let low = middle(of: app.buttons["App 3"], in: app)

        low.press(forDuration: 0.05, thenDragTo: high)
        XCTAssertTrue(wait { !isReachable(first) }, "A drag that began on an icon did not scroll the rail:\n\(app.debugDescription)")
        XCTAssertFalse(sent(app, "launchApplication"), "The drag opened an app: \(SentCommands.lines(in: app))")
        XCTAssertFalse(app.buttons["New window"].exists, "The drag opened the windows card")

        for _ in 0..<5 where !isReachable(first) {
            high.press(forDuration: 0.02, thenDragTo: low, withVelocity: .fast, thenHoldForDuration: 0)
            _ = wait(2) { isReachable(first) }
        }
        XCTAssertTrue(isReachable(first), "Flicks that began on an icon did not scroll the rail back:\n\(app.debugDescription)")

        for _ in 0..<6 where !isReachable(last) {
            low.press(forDuration: 0.05, thenDragTo: high)
            _ = wait(2) { isReachable(last) }
        }
        XCTAssertTrue(isReachable(last), "The last app was never reached:\n\(app.debugDescription)")
        XCTAssertFalse(sent(app, "launchApplication"), "Scrolling opened an app: \(SentCommands.lines(in: app))")

        last.tap()
        XCTAssertTrue(wait { sent(app, "launchApplication", app: "seed.app\(Self.appCount)") }, "An app scrolled to did not open on a tap: \(SentCommands.lines(in: app))")
    }

    @MainActor
    func testASwipeFromAnIconPagesThePortraitDockAndOpensNothing() throws {
        let app = launch(landscape: false)
        let first = app.buttons["App 1"]
        let start = app.buttons["App 4"].frame
        let origin = app.coordinate(withNormalizedOffset: .zero)

        origin.withOffset(CGVector(dx: start.midX, dy: start.midY))
            .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: 4, dy: start.midY)))
        XCTAssertTrue(wait { !isReachable(first) }, "A swipe that began on an icon did not page the dock:\n\(app.debugDescription)")
        XCTAssertFalse(sent(app, "launchApplication"), "The swipe opened an app: \(SentCommands.lines(in: app))")
        XCTAssertFalse(app.buttons["New window"].exists, "The swipe opened the windows card")
    }

    @MainActor
    func testAHoldInTheRailOpensTheWindowsCardWithoutOpeningTheAppAndATapOpensIt() throws {
        let app = launch(landscape: true)
        let row = app.buttons["New window"]

        app.buttons["App 4"].press(forDuration: 0.8)
        XCTAssertTrue(row.waitForExistence(timeout: 3), "The hold did not open the card:\n\(app.debugDescription)")
        XCTAssertTrue(row.isHittable, "The card's row is behind something: \(row.frame)")
        XCTAssertTrue(app.buttons["App 4 window 1"].exists, "The card is not the held app's:\n\(app.debugDescription)")
        XCTAssertFalse(sent(app, "seed.app4"), "The hold also opened the app: \(SentCommands.lines(in: app))")

        app.buttons["App 3"].press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["App 3 window 1"].waitForExistence(timeout: 3), "Holding another icon did not move the card to it:\n\(app.debugDescription)")
        row.tap()
        XCTAssertTrue(wait { sent(app, "openNewWindow", app: "seed.app3") }, "The card's row did nothing: \(SentCommands.lines(in: app))")
        XCTAssertTrue(row.waitForNonExistence(timeout: 3), "The card stayed up after its row was chosen")

        app.buttons["App 1"].tap()
        XCTAssertTrue(wait { sent(app, "launchApplication", app: "seed.app1") }, "A tap did not open the app: \(SentCommands.lines(in: app))")
    }

    @MainActor
    func testAHoldSlidOntoACardRowPicksItAndTheRailStaysPut() throws {
        let app = launch(landscape: true)
        let fourth = app.buttons["App 4"]
        let row = app.buttons["New window"]
        // The row is only somewhere once the card is up, so the card is opened once to learn where.
        fourth.press(forDuration: 0.8)
        XCTAssertTrue(row.waitForExistence(timeout: 3), "The hold did not open the card:\n\(app.debugDescription)")
        let target = row.frame
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)).tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 3), "A tap beside the card did not close it")

        let origin = app.coordinate(withNormalizedOffset: .zero)
        middle(of: fourth, in: app).press(forDuration: 0.8, thenDragTo: origin.withOffset(CGVector(dx: target.midX, dy: target.midY)))
        XCTAssertTrue(wait { sent(app, "openNewWindow", app: "seed.app4") }, "Lifting on the row did not pick it: \(SentCommands.lines(in: app))")
        XCTAssertFalse(sent(app, "launchApplication"), "The slide also opened the app: \(SentCommands.lines(in: app))")
        XCTAssertTrue(row.waitForNonExistence(timeout: 3), "The card stayed up after its row was picked")

        // Slid up the rail, the way that scrolls it: the other way only pulls at its top edge.
        let first = app.buttons["App 1"]
        let before = first.frame
        middle(of: fourth, in: app).press(forDuration: 0.8, thenDragTo: middle(of: first, in: app))
        XCTAssertTrue(app.buttons["App 4 window 1"].waitForExistence(timeout: 3), "The hold did not open the card:\n\(app.debugDescription)")
        XCTAssertEqual(first.frame, before, "A hold slid along the rail scrolled it from under the card")
    }

    @MainActor
    func testThePortraitDockOpensAnAppOnATapAndItsWindowsCardOnAHold() throws {
        let app = launch(landscape: false)

        app.buttons["App 1"].tap()
        XCTAssertTrue(wait { sent(app, "launchApplication", app: "seed.app1") }, "A tap did not open the app: \(SentCommands.lines(in: app))")

        // The second app has two windows, so a tap asks which instead of opening it.
        app.buttons["App 2"].tap()
        XCTAssertTrue(app.buttons["App 2 window 2"].waitForExistence(timeout: 3), "A tap on an app with two windows did not offer them:\n\(app.debugDescription)")
        XCTAssertFalse(sent(app, "seed.app2"), "The tap opened the app before a window was chosen: \(SentCommands.lines(in: app))")

        app.buttons["App 3"].press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["App 3 window 1"].waitForExistence(timeout: 3), "The hold did not move the card to the held app:\n\(app.debugDescription)")
        XCTAssertTrue(app.buttons["New window"].exists, "The card lost its rows")
        XCTAssertFalse(sent(app, "seed.app3"), "The hold also opened the app: \(SentCommands.lines(in: app))")
    }
}
