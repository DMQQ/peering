//
//  ConnectTabTests.swift
//  PeeringUITests
//
//  The Connect tab in the states the previews draw (`PreviewState`), launched with Bonjour off so a real Mac on
//  the network cannot change what is listed.
//

import XCTest

final class ConnectTabTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// `state` is a `PreviewState` launch name: `noMacs`, `pairedMacsAway` or `macsNearby`.
    @MainActor
    private func launch(_ state: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-Peering.hasSeenWelcome", "1", "-Peering.hasDismissedFirstConnection", "1", "-Peering.hasSeenTourConnect", "1",
            "-Peering.hasSeenTourServers", "1", "-Peering.hasSeenTourShell", "1",
            "-Peering.hasSeenTourTerminal", "1", "-Peering.hasSeenTourScreen", "1",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-Peering.seedConnectState", state,
            "-Peering.resumeWhenReachable", "0", "-Peering.lastHostID", "", "-Peering.lastHostName", "",
        ]
        app.launch()
        return app
    }

    @MainActor
    func testWithNothingPairedTrustedMacsSaysHowOneArrivesAndNearbyIsLooking() throws {
        let app = launch("noMacs")
        XCTAssertTrue(
            app.staticTexts["A Mac appears here after your first secure pairing."].waitForExistence(timeout: 10),
            "\(app.debugDescription)"
        )
        XCTAssertTrue(app.staticTexts["Looking for Macs on this network…"].exists, "Nearby should say it is still looking.")
    }

    @MainActor
    func testSearchAgainSpinsBrieflyAndComesBack() throws {
        let app = launch("macsNearby")
        let searchAgain = app.buttons["Search again"]
        XCTAssertTrue(searchAgain.waitForExistence(timeout: 10))
        XCTAssertTrue(searchAgain.isEnabled)
        searchAgain.tap()
        XCTAssertFalse(searchAgain.isEnabled, "The button should show it was heard by spinning.")
        let back = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: searchAgain)
        wait(for: [back], timeout: 5)
    }

    @MainActor
    func testAnUnpairedMacNearbyIsListedAndPairedMacsAreTrusted() throws {
        let app = launch("macsNearby")
        let office = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Office iMac'")).firstMatch
        XCTAssertTrue(office.waitForExistence(timeout: 10), "The unpaired Mac nearby should be listed:\n\(app.debugDescription)")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Mac Studio'")).firstMatch.exists)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'MacBook Pro'")).firstMatch.exists)
    }

    /// The menu and a dial read one route decision. The seeded Macs have no pin on file, so the relay and Tailscale
    /// are offered for neither.
    @MainActor
    func testLANIsOfferedForTheMacBonjourLists() throws {
        let app = launch("macsNearby")
        openConnectionOptions(app, hostID: "preview-mac-studio")
        XCTAssertTrue(app.buttons["Connect via LAN"].isEnabled, "Mac Studio is listed nearby.")
        XCTAssertFalse(app.buttons["Connect via Relay"].isEnabled)
        XCTAssertFalse(app.buttons["Connect via Tailscale"].isEnabled)
    }

    @MainActor
    func testLANIsNotOfferedForAMacAwayFromThisNetwork() throws {
        let app = launch("macsNearby")
        openConnectionOptions(app, hostID: "preview-macbook-pro")
        XCTAssertFalse(app.buttons["Connect via LAN"].isEnabled, "MacBook Pro is not on this network.")
    }

    @MainActor
    func testConnectByAddressOpensItsSheetAndCloses() throws {
        let app = launch("pairedMacsAway")
        let open = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Connect by address'")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10), "\(app.debugDescription)")
        open.tap()
        XCTAssertTrue(app.staticTexts["Connect by Address"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.textFields["Mac address"].exists)
        XCTAssertTrue(app.textFields["Port"].exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["Connect by Address"].waitForNonExistence(timeout: 3))
    }

    @MainActor
    func testPairElsewhereOpensItsSheetWithPairDisabledUntilAnIDIsTyped() throws {
        let app = launch("pairedMacsAway")
        let open = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pair with a Mac elsewhere'")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10), "\(app.debugDescription)")
        open.tap()
        XCTAssertTrue(app.staticTexts["Pair from Another Network"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Pair"].isEnabled, "Nothing to pair with before an ID is typed.")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["Pair from Another Network"].waitForNonExistence(timeout: 3))
    }

    @MainActor
    private func openConnectionOptions(_ app: XCUIApplication, hostID: String) {
        let options = app.buttons["connection-options-\(hostID)"]
        XCTAssertTrue(options.waitForExistence(timeout: 10), "\(app.debugDescription)")
        options.tap()
        XCTAssertTrue(app.buttons["Connect via LAN"].waitForExistence(timeout: 3), "\(app.debugDescription)")
    }
}
