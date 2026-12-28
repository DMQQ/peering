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
            "-Peering.hasSeenTourTerminal", "1", "-Peering.hasSeenScreenWalkthrough", "1",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-Peering.seedConnectState", state,
            "-Peering.resumeWhenReachable", "0", "-Peering.lastHostID", "", "-Peering.lastHostName", "",
        ]
        app.launch()
        return app
    }

    @MainActor
    func testWithNoMacsTheListSaysItIsStillLooking() throws {
        let app = launch("noMacs")
        XCTAssertTrue(app.staticTexts["Looking for Macs on this network…"].waitForExistence(timeout: 10), "\(app.debugDescription)")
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

    /// Two paired Macs give every button on their cards twice, so each says whose it is, and the Mac is reached before them.
    @MainActor
    func testACardsButtonsNameTheirMacAndFollowIt() throws {
        let app = launch("pairedMacsAway")
        XCTAssertTrue(app.buttons["Agents, Mac Studio"].waitForExistence(timeout: 10), "\(app.debugDescription)")
        let labels = app.buttons.allElementsBoundByIndex.map(\.label)
        for mac in ["Mac Studio", "MacBook Pro"] {
            let card = try XCTUnwrap(labels.firstIndex { $0.hasPrefix(mac) }, "No card for \(mac): \(labels)")
            for button in ["More connection options", "Agents", "Terminals", "Files"] {
                let index = try XCTUnwrap(labels.firstIndex(of: "\(button), \(mac)"), "No \(button) for \(mac): \(labels)")
                XCTAssertLessThan(card, index, "\(button) comes before its Mac: \(labels)")
            }
        }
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
        openAlternative("Enter address", app)
        XCTAssertTrue(app.staticTexts["Connect by Address"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.textFields["Mac address"].exists)
        XCTAssertTrue(app.textFields["Port"].exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["Connect by Address"].waitForNonExistence(timeout: 3))
    }

    @MainActor
    func testPairElsewhereOpensItsSheetWithPairDisabledUntilAnIDIsTyped() throws {
        let app = launch("pairedMacsAway")
        openAlternative("On another network? Use its device ID", app)
        XCTAssertTrue(app.staticTexts["Pair from Another Network"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Pair"].isEnabled, "Nothing to pair with before an ID is typed.")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["Pair from Another Network"].waitForNonExistence(timeout: 3))
    }

    /// The other ways to reach a Mac, on the page the plus button opens.
    @MainActor
    private func openAlternative(_ name: String, _ app: XCUIApplication) {
        let add = app.buttons["Add a Mac"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "\(app.debugDescription)")
        add.tap()
        let open = app.buttons[name]
        XCTAssertTrue(open.waitForExistence(timeout: 5), "\(app.debugDescription)")
        // Pinned over the page's end, where on a short phone it takes the tap meant for what is under it.
        let pinned = app.buttons["Set up with your AI"]
        for _ in 0..<4 where !open.isHittable || (pinned.exists && open.frame.maxY > pinned.frame.minY) { app.swipeUp() }
        open.tap()
    }

    @MainActor
    private func openConnectionOptions(_ app: XCUIApplication, hostID: String) {
        let options = app.buttons["connection-options-\(hostID)"]
        XCTAssertTrue(options.waitForExistence(timeout: 10), "\(app.debugDescription)")
        options.tap()
        XCTAssertTrue(app.buttons["Connect via LAN"].waitForExistence(timeout: 3), "\(app.debugDescription)")
    }
}
