//
//  OnboardingShotTests.swift
//  PeeringUITests
//
//  The first-run tour: every page in order, and each page's screenshot is attached to check its art resolves and fits the frame.
//

import XCTest

final class OnboardingShotTests: XCTestCase {

    /// The tour's pages, in order; the paywall follows the last.
    private let titles = [
        "Your Mac. Wherever you are.",
        "Your Mac, in your hands",
        "Agents and terminals, too",
        "Unlock it with Face ID",
        "Pair once with six digits",
        "Add Peering to your Mac",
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
            "-Peering.hasSeenWelcome", "0", "-Peering.developerPlanOverride", "free", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-Peering.resumeWhenReachable", "0", "-Peering.lastHostID", "", "-Peering.lastHostName", "",
        ]
        app.launch()

        let start = app.buttons["See how it works"]
        XCTAssertTrue(waitUntilHittable(start), "No landing screen:\n\(app.debugDescription)")
        sleep(1)
        capture(app, "tour-0")

        // Across the picture a swipe turns the clips; across the headline it turns the page.
        app.swipeLeft()
        XCTAssertTrue(app.buttons["Video 2 of 3"].isSelected, "A swipe on the clip did not show the next one:\n\(app.debugDescription)")
        capture(app, "tour-reel")
        app.buttons["Video 1 of 3"].tap()
        let landing = app.coordinate(withNormalizedOffset: .zero)
        let screen = app.windows.firstMatch.frame.size
        landing.withOffset(CGVector(dx: screen.width * 0.9, dy: screen.height * 0.74))
            .press(forDuration: 0.05, thenDragTo: landing.withOffset(CGVector(dx: screen.width * 0.1, dy: screen.height * 0.74)))

        // The pages are dragged as well as stepped by the button.
        XCTAssertTrue(waitUntilHittable(app.staticTexts[titles[0]]), "No first page:\n\(app.debugDescription)")
        app.swipeLeft()
        XCTAssertTrue(waitUntilHittable(app.staticTexts[titles[1]]), "A swipe did not turn the page:\n\(app.debugDescription)")
        app.swipeRight()

        // Dragged by the words too, which sit in a scroll view of their own.
        XCTAssertTrue(waitUntilHittable(app.staticTexts[titles[0]]), "Could not swipe back:\n\(app.debugDescription)")
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let height = app.windows.firstMatch.frame.height
        let width = app.windows.firstMatch.frame.width
        origin.withOffset(CGVector(dx: width * 0.85, dy: height * 0.75))
            .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: width * 0.1, dy: height * 0.75)))
        XCTAssertTrue(waitUntilHittable(app.staticTexts[titles[1]]), "A drag on the words did not turn the page:\n\(app.debugDescription)")
        app.swipeRight()

        for (number, title) in titles.enumerated() {
            let heading = app.staticTexts[title]
            XCTAssertTrue(waitUntilHittable(heading), "Page \(number + 1) should be \(title):\n\(app.debugDescription)")
            capture(app, "tour-\(number + 1)")
            let next = app.buttons["Next"]
            XCTAssertTrue(waitUntilHittable(next), "Page \(number + 1) has no Next:\n\(app.debugDescription)")
            next.tap()
        }
        XCTAssertTrue(waitUntilHittable(app.buttons["Restore purchases"]), "No paywall:\n\(app.debugDescription)")
        XCTAssertFalse(app.buttons["Skip"].exists, "The tour can be skipped")
        sleep(3)
        XCTAssertFalse(app.buttons["Next"].exists, "The paywall has its own button, not Next")
        capture(app, "tour-9")
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
