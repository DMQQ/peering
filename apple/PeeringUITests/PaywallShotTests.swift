//
//  PaywallShotTests.swift
//  PeeringUITests
//
//  Settings' "Upgrade to Pro" opens the paywall for that reason, and the page reaches its
//  footer. Screenshots of the top, middle and bottom are attached for a look at the layout.
//

import XCTest

final class PaywallShotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testUpgradeInSettingsOpensThePaywallForThatReason() throws {
        let app = XCUIApplication()
        // The first-connection guide covers the tabs until it is dismissed, and each tour hint covers its tab.
        // Grandfathered: an install with nothing bought and no earlier free install opens on the unlock paywall and never reaches Settings.
        // The plan override is emptied because the tour tests leave theirs saved in the app.
        app.launchArguments = [
            "-Peering.grandfathered", "1", "-Peering.developerPlanOverride", "",
            "-Peering.hasSeenWelcome", "1", "-Peering.hasDismissedFirstConnection", "1", "-Peering.hasSeenTourConnect", "1",
            "-Peering.hasSeenTourServers", "1", "-Peering.hasSeenTourShell", "1",
            "-Peering.hasSeenTourTerminal", "1", "-Peering.hasSeenScreenWalkthrough", "1",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-Peering.resumeWhenReachable", "0", "-Peering.lastHostID", "", "-Peering.lastHostName", "",
        ]
        app.launch()

        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15), "No Settings tab:\n\(app.debugDescription)")
        settings.tap()

        let upgrade = app.buttons["Upgrade to Pro"]
        for _ in 0..<10 where !upgrade.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(upgrade.isHittable, "The Settings row was never reached:\n\(app.debugDescription)")
        upgrade.tap()

        XCTAssertTrue(
            app.staticTexts["Connect from anywhere"].waitForExistence(timeout: 10),
            "The paywall did not open with the upgrade reason:\n\(app.debugDescription)"
        )
        XCTAssertTrue(plan("Lifetime", in: app).waitForExistence(timeout: 10), "No plans:\n\(app.debugDescription)")
        assertPlansAreAboveTheBuyBar(app, last: "Lifetime", commitment: "until you cancel.")
        capture(app, "1-paywall-top")

        let restore = app.buttons["Restore purchases"]
        for _ in 0..<6 where !restore.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(restore.isHittable, "The paywall's footer was never reached:\n\(app.debugDescription)")
        capture(app, "2-paywall-bottom")
    }

    @MainActor
    func testTheTourEndsWithWhatAPlanOpensAboveThePlans() throws {
        let app = tourAtThePaywall()
        let lastBenefit = app.staticTexts["Encrypted end to end, no account"]
        let pro = plan("Pro", in: app)
        let lifetime = plan("Lifetime", in: app)
        XCTAssertTrue(pro.isSelected, "Pro is not the plan chosen first")
        XCTAssertLessThan(lastBenefit.frame.maxY, pro.frame.minY, "The plans come before what they open")
        capture(app, "tour-paywall-pro")

        lifetime.tap()
        XCTAssertTrue(lifetime.isSelected)
        XCTAssertFalse(pro.isSelected)
        capture(app, "tour-paywall-lifetime")
    }

    @MainActor
    func testBothPlansShowWithoutScrolling() throws {
        let app = tourAtThePaywall()
        assertPlansAreAboveTheBuyBar(app, last: "Lifetime", commitment: "until you cancel.")
        capture(app, "tour-paywall-fits")
    }

    /// German has the longest words of the ten languages.
    @MainActor
    func testBothPlansShowWithoutScrollingInGerman() throws {
        let app = tourAtThePaywall(["-AppleLanguages", "(de)"], start: "So funktioniert es", next: "Weiter")
        assertPlansAreAboveTheBuyBar(app, last: "Lebenslang", commitment: "bis du kündigst.")
        capture(app, "tour-paywall-german")
    }

    @MainActor
    private func assertPlansAreAboveTheBuyBar(_ app: XCUIApplication, last: String, commitment ending: String) {
        let commitment = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", ending)).firstMatch
        XCTAssertTrue(commitment.exists, "No line above the buy button:\n\(app.debugDescription)")
        XCTAssertLessThanOrEqual(plan(last, in: app).frame.maxY, commitment.frame.minY, "\(last) is under the buy bar")
    }

    @MainActor
    func testThePlansFitAtTheLargestTextSize() throws {
        let app = tourAtThePaywall(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let lifetime = plan("Lifetime", in: app)
        for _ in 0..<8 where !lifetime.isHittable { app.swipeUp() }
        XCTAssertTrue(lifetime.isHittable, "Lifetime was never reached:\n\(app.debugDescription)")
        capture(app, "tour-paywall-largest")
        XCTAssertLessThanOrEqual(lifetime.frame.maxX, app.windows.firstMatch.frame.maxX)
    }

    @MainActor
    private func tourAtThePaywall(_ extra: [String] = [], start startLabel: String = "See how it works", next nextLabel: String = "Next") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-Peering.hasSeenWelcome", "0", "-Peering.developerPlanOverride", "free", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-Peering.resumeWhenReachable", "0", "-Peering.lastHostID", "", "-Peering.lastHostName", "",
        ] + extra
        app.launch()
        let start = app.buttons[startLabel]
        XCTAssertTrue(start.waitForExistence(timeout: 15), "No landing screen:\n\(app.debugDescription)")
        start.tap()
        let pro = plan("Pro", in: app)
        let next = app.buttons[nextLabel]
        for _ in 0..<12 where !(pro.exists && !next.exists) {
            if next.waitForExistence(timeout: 3), next.isHittable { next.tap() }
        }
        XCTAssertTrue(pro.waitForExistence(timeout: 10), "No plans:\n\(app.debugDescription)")
        XCTAssertTrue(next.waitForNonExistence(timeout: 5), "The tour never reached its last page:\n\(app.debugDescription)")
        return app
    }

    private func plan(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
