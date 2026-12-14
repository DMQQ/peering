//
//  OnboardingShotTests.swift
//  PeeringUITests
//
//  The first-run tour: the landing's "See how it works" leads through every page in order, and
//  each page's screenshot is attached to check its art resolves and fits the frame.
//

import XCTest

final class OnboardingShotTests: XCTestCase {

    /// The tour's pages, in order; the last offers the plans instead of Next.
    private let titles = [
        "Your Mac, under your fingers",
        "Pair once. Stay connected.",
        "Away from home? Use Tailscale.",
        "Away from home? Use Tailscale",
        "Add Peering to your Mac",
        "Start free. Go farther when you need.",
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Hittable, not merely present: a paged view keeps its neighbours in the tree, and a button that is fading in drops an early tap.
    @MainActor
    private func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let hittable = NSPredicate(format: "isHittable == true")
        let expectation = XCTNSPredicateExpectation(predicate: hittable, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    @MainActor
    func testTheTourShowsEveryPageInOrder() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-Peering.hasSeenWelcome", "0", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-Peering.resumeWhenReachable", "0", "-Peering.lastHostID", "", "-Peering.lastHostName", "",
        ]
        app.launch()

        let start = app.buttons["See how it works"]
        XCTAssertTrue(waitUntilHittable(start, timeout: 15), "The landing never offered the tour:\n\(app.debugDescription)")
        start.tap()

        for (number, title) in titles.enumerated() {
            let heading = app.staticTexts[title]
            XCTAssertTrue(waitUntilHittable(heading), "Page \(number + 1) should be \(title):\n\(app.debugDescription)")
            capture(app, "tour-\(number + 1)")
            guard number < titles.count - 1 else { break }
            let next = app.buttons["Next"]
            XCTAssertTrue(waitUntilHittable(next), "Page \(number + 1) has no Next:\n\(app.debugDescription)")
            next.tap()
        }
        XCTAssertFalse(app.buttons["Next"].exists, "The plans page is the last, so it has no Next")
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
