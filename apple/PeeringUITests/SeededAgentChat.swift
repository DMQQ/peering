//
//  SeededAgentChat.swift
//  PeeringUITests
//
//  Launches the app with a pretend Mac and a seeded agent chat, and walks to it, so a chat can be
//  driven with no host. The seeds are DEBUG-only (`AgentSeed+Scenarios.swift`).
//

import XCTest

enum SeededAgentChat {
    /// `plan` is a `RelayPlan` raw value (`free`, `relay`, `pro`).
    @MainActor
    static func launch(scenario: String, plan: String = "pro", language: String = "en", locale: String = "en_US", extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-Peering.hasSeenWelcome", "1", "-Peering.hasDismissedFirstConnection", "1", "-Peering.hasSeenTourConnect", "1",
            "-Peering.hasSeenTourServers", "1", "-Peering.hasSeenTourShell", "1",
            "-Peering.hasSeenTourTerminal", "1", "-Peering.hasSeenScreenWalkthrough", "1",
            "-AppleLanguages", "(\(language))", "-AppleLocale", locale,
            "-Peering.seedAgentChat", "1", "-Peering.seedFakeMac", "1",
            "-Peering.seedAgentScenario", scenario,
            "-Peering.developerPlanOverride", plan,
            "-Peering.resumeWhenReachable", "0", "-Peering.lastHostID", "", "-Peering.lastHostName", "",
            // Files reopens where it was last, which a previous test may have moved; every test starts at home.
            "-Peering.lastFilesFolders", "{}",
            // The id of `WhatsNewRelease.current`: a fresh simulator has seen no release, and its sheet covers the session and takes the first touch.
            "-Peering.lastSeenWhatsNew", "2026-10-11",
        ] + extraArguments
        app.launch()
        return app
    }

    /// The terminals hub, through the mode chooser a Mac connection opens on: its "Agents, files and terminals" tile, or the terminal button beside the Mac's name once a mode is already chosen.
    @MainActor
    static func openHub(_ app: XCUIApplication) {
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Agents, files and terminals'")).firstMatch
        if tile.waitForExistence(timeout: 15) {
            tile.tap()
            return
        }
        let terminals = app.buttons["Open Mac terminals"]
        XCTAssertTrue(terminals.waitForExistence(timeout: 5), "The pretend Mac never reached its session screen:\n\(app.debugDescription)")
        terminals.tap()
    }

    /// The Agents page of the terminals hub, where chats are listed.
    @MainActor
    static func openAgentsHub(_ app: XCUIApplication) {
        openHub(app)
        // The tab's label carries the open count ("Agents, 1"), so match its start.
        let agents = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Agents'")).firstMatch
        if agents.waitForExistence(timeout: 3) { agents.tap() }
    }

    /// The strip shows two tabs at a time, so Files is reached the way a person reaches it: sliding the strip a tab at a time.
    @MainActor
    static func openFilesTab(_ app: XCUIApplication) {
        let files = app.buttons["Files"]
        XCTAssertTrue(files.waitForExistence(timeout: 5), "The hub should offer Files:\n\(app.debugDescription)")
        if files.isHittable {
            files.tap()
            return
        }
        let strip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Agents' OR label BEGINSWITH 'Terminals'"))
        for _ in 0..<3 where !files.isHittable {
            strip.firstMatch.swipeLeft()
        }
        files.tap()
    }

    /// The card of a seeded chat, found by the folder its title names. The card is one element, so the label is its own and not a child's.
    @MainActor
    static func chatCard(_ app: XCUIApplication, folder: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == 'chat-row' AND label CONTAINS %@", folder)).firstMatch
    }

    @MainActor
    static func openChat(_ app: XCUIApplication, folder: String = "orders-service") {
        openAgentsHub(app)
        let card = chatCard(app, folder: folder)
        XCTAssertTrue(card.waitForExistence(timeout: 10), "The seeded chat is not listed:\n\(app.debugDescription)")
        card.tap()
    }
}
