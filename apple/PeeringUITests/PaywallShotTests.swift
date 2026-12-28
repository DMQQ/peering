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
        app.launchArguments = [
            "-Peering.grandfathered", "1",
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
        capture(app, "1-paywall-top")

        let restore = app.buttons["Restore purchases"]
        for _ in 0..<6 where !restore.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(restore.isHittable, "The paywall's footer was never reached:\n\(app.debugDescription)")
        capture(app, "2-paywall-bottom")
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
