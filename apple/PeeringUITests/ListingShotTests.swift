import XCTest

/// Drives one language through the screens an App Store listing shows, against a real Mac host.
/// Reads its labels from /Users/Shared/peering-labels.json so one test serves every language.
final class ListingShotTests: XCTestCase {
    private var skipLabel = "Skip"
    /// Set by marketing/appstore/capture.py and lock.py, which also stage the Mac and the labels file it reads; anywhere else it has nothing to photograph.
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PEERING_STORE_CAPTURE"] == "1", "Run by the App Store capture scripts only")
    }


    @MainActor
    func testScenes() throws {
        continueAfterFailure = false
        let raw = try Data(contentsOf: URL(fileURLWithPath: "/Users/Shared/peering-labels.json"))
        let L = try JSONSerialization.jsonObject(with: raw) as! [String: String]
        skipLabel = L["Skip"]!
        let app = XCUIApplication()
        app.launchArguments = [
            "-Peering.hasSeenWelcome", "1", "-Peering.hasSeenTourConnect", "1",
            "-Peering.hasSeenTourServers", "1", "-Peering.hasSeenTourShell", "1",
            "-Peering.hasSeenTourTerminal", "1", "-Peering.hasSeenScreenWalkthrough", "1",
            "-AppleLanguages", "(\(L["lang"]!))", "-AppleLocale", L["locale"]!,
            "-Peering.seedAgentHistory", "1", "-Peering.showAllAgents", "1", "-Peering.seedAgentChat", "1", "-Peering.resumeWhenReachable", "0", "-Peering.lastHostID", "", "-Peering.lastHostName", "",
        ]
        addUIInterruptionMonitor(withDescription: "alerts") { alert in
            let n = alert.buttons.count
            if n > 0 { alert.buttons.element(boundBy: n - 1).tap(); return true }
            return false
        }
        app.launch()
        sleep(4)
        let leftover = app.buttons[L["Apps"]!].firstMatch
        if leftover.exists {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'MacBook'")).firstMatch.tap(); sleep(1)
            press(app, L["Quit"]!); sleep(4)
        }
        capture(app, "01-connect")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.845, dy: 0.947)).tap(); sleep(2)
        capture(app, "05-settings")
        app.terminate(); app.launch(); sleep(5)

        var inSession = false
        for attempt in 0..<3 where !inSession {
            let more = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'connection-options-'")).firstMatch
            if more.waitForExistence(timeout: 20) {
                more.tap(); sleep(1)
                app.buttons[L["Connect via Relay"]!].firstMatch.tap()
            }
            inSession = app.buttons[L["Apps"]!].firstMatch.waitForExistence(timeout: 40)
            if !inSession && attempt < 2 { app.terminate(); app.launch(); sleep(5) }
        }
        sleep(4)

        press(app, L["Apps"]!); sleep(3)
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'orders-service'")).firstMatch
        if !row.waitForExistence(timeout: 8) { capture(app, "08-fail") }
        XCTAssertTrue(row.exists, "no demo window row")
        row.tap(); sleep(12)

        press(app, L["Shortcuts"]!); sleep(2)
        capture(app, "04-shortcuts")
        press(app, L["Shortcuts"]!); sleep(1)

        press(app, L["Keyboard"]!); sleep(2)
        capture(app, "03-keyboard")
        press(app, L["Hide keyboard"]!); sleep(6)
        capture(app, "02-session")

        press(app, L["Open Mac terminals"]!); sleep(3)
        let agents = app.buttons[L["Agents"]!].firstMatch
        if agents.waitForExistence(timeout: 4) { agents.tap(); sleep(2) }
        capture(app, "06-agents")

        let chat = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'orders-service'")).firstMatch
        if chat.waitForExistence(timeout: 6) { chat.tap(); sleep(3) }
        capture(app, "09-chat")
    }

    @MainActor
    func testChatScene() throws {
        continueAfterFailure = false
        let raw = try Data(contentsOf: URL(fileURLWithPath: "/Users/Shared/peering-labels.json"))
        let L = try JSONSerialization.jsonObject(with: raw) as! [String: String]
        skipLabel = L["Skip"]!
        let app = XCUIApplication()
        app.launchArguments = [
            "-Peering.hasSeenWelcome", "1", "-Peering.hasSeenTourConnect", "1",
            "-Peering.hasSeenTourServers", "1", "-Peering.hasSeenTourShell", "1",
            "-Peering.hasSeenTourTerminal", "1", "-Peering.hasSeenScreenWalkthrough", "1",
            "-AppleLanguages", "(\(L["lang"]!))", "-AppleLocale", L["locale"]!,
            "-Peering.seedAgentHistory", "1", "-Peering.showAllAgents", "1", "-Peering.seedAgentChat", "1",
            "-Peering.resumeWhenReachable", "0", "-Peering.lastHostID", "", "-Peering.lastHostName", "",
        ]
        app.launchEnvironment["PEERING_SEED_AGENT_CHAT"] = "1"
        app.launch()
        let more = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'connection-options-'")).firstMatch
        if more.waitForExistence(timeout: 20) {
            more.tap(); sleep(1)
            app.buttons[L["Connect via Relay"]!].firstMatch.tap()
        }
        XCTAssertTrue(app.buttons[L["Apps"]!].firstMatch.waitForExistence(timeout: 40), "not connected")
        sleep(4)
        press(app, L["Open Mac terminals"]!); sleep(3)
        let agents = app.buttons[L["Agents"]!].firstMatch
        if agents.waitForExistence(timeout: 4) { agents.tap(); sleep(2) }
        let chat = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'orders-service'")).firstMatch
        _ = chat.waitForExistence(timeout: 20)
        capture(app, "08-fail")
        XCTAssertTrue(chat.exists, "no seeded chat card")
        chat.tap(); sleep(3)
        capture(app, "09-chat")
    }

    // MARK: Store art, second set (marketing/appstore/capture_v2.py)

    @MainActor
    func testStoreSession() throws {
        let app = seededStoreApp()
        sleep(5)
        // The dock reopens the sheet it was left with.
        if app.buttons["Dragging"].exists { press(app, "Trackpad"); sleep(2) }
        capture(app, "v2-session")

        press(app, "Trackpad"); sleep(2)
        capture(app, "v2-trackpad")
        press(app, "Trackpad"); sleep(2)

        press(app, "Shortcuts"); sleep(2)
        capture(app, "v2-shortcuts")
        press(app, "Shortcuts"); sleep(1)

        press(app, "Keyboard"); sleep(3)
        capture(app, "v2-keyboard")
        press(app, "Hide keyboard"); sleep(2)
    }

    /// The picture pinched in until the desktop's windows fill more of an upright phone.
    @MainActor
    func testStoreZoom() throws {
        let app = seededStoreApp(extraArguments: ["-Peering.seedPictureZoom", "2.0", "-Peering.seedPicturePan", "130,0"])
        sleep(5)
        // The dock reopens the sheet it was left with, and the sheet would cover the picture.
        if app.buttons["Dragging"].exists { press(app, "Trackpad"); sleep(2) }
        capture(app, "v2-zoom")
    }

    /// Sideways, where the whole desktop fills the phone.
    @MainActor
    func testStoreLandscape() throws {
        let app = seededStoreApp()
        sleep(5)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(8)
        // `app.screenshot()` transposes a sideways phone and clips it.
        capture(XCUIScreen.main.screenshot(), "v2-landscape")
    }

    /// The approval reaches the Lock Screen as the chat's Live Activity, so the phone is locked on a waiting chat.
    @MainActor
    func testStoreAgents() throws {
        let app = seededStoreApp()
        sleep(5)
        SeededAgentChat.openAgentsHub(app); sleep(3)
        // The first tap after launch can be spent folding the status pill away.
        if !app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Routines'")).firstMatch.exists { SeededAgentChat.openAgentsHub(app); sleep(3) }
        if app.buttons["Got it"].waitForExistence(timeout: 3) { app.buttons["Got it"].tap(); sleep(2) }
        capture(app, "v2-agents")
        SeededAgentChat.chatCard(app, folder: "orders-service").tap(); sleep(3)
        capture(app, "v2-chat")
        XCUIDevice.shared.press(.home); sleep(3)
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton")); sleep(2)
        XCUIDevice.shared.press(.home); sleep(5)
        // The first card from an app asks to be allowed, inside the card itself.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons.matching(NSPredicate(format: "label IN {'Allow', 'Always Allow'}")).firstMatch
        if allow.waitForExistence(timeout: 3) { allow.tap(); sleep(3) }
        capture(XCUIScreen.main.screenshot(), "v2-lock")
    }

    /// The large screens (iPad, iPhone Duo). Whatever a screen lacks is skipped rather than failed: the two lay their controls out differently.
    /// Run it twice on a new simulator: the first keyboard it ever opens shows a tip over the keys.
    @MainActor
    func testStorePad() throws {
        let app = seededStoreApp()
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(8)
        let shoot = { (name: String) in self.capture(XCUIScreen.main.screenshot(), name) }
        let tap = { (label: String) -> Bool in
            let button = app.buttons[label].firstMatch
            guard button.waitForExistence(timeout: 5), button.isHittable else { return false }
            button.tap(); sleep(3)
            return true
        }
        shoot("v2-pad-session")
        for panel in ["Shortcuts", "Keyboard", "Apps"] where tap(panel) {
            shoot("v2-pad-\(panel.lowercased())")
            _ = tap(panel == "Keyboard" ? "Hide keyboard" : panel)
        }
        SeededAgentChat.openAgentsHub(app); sleep(3)
        if !app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Routines'")).firstMatch.exists { SeededAgentChat.openAgentsHub(app); sleep(3) }
        if app.buttons["Got it"].waitForExistence(timeout: 3) { app.buttons["Got it"].tap(); sleep(2) }
        shoot("v2-pad-agents")
        SeededAgentChat.chatCard(app, folder: "orders-service").tap(); sleep(4)
        shoot("v2-pad-chat")
    }

    @MainActor
    private func seededStoreApp(extraArguments: [String] = []) -> XCUIApplication {
        skipLabel = "Skip"
        let picture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../marketing/appstore/demo/desktop.png").standardized.path
        return SeededAgentChat.launch(scenario: "bashAsk", extraArguments: ["-Peering.seedPicture", picture, "-Peering.seedMacName", "Studio", "-Peering.lastSeenWhatsNew", "2026-10-11"] + extraArguments)
    }

    @MainActor
    private func press(_ app: XCUIApplication, _ label: String) {
        let skip = app.buttons[skipLabel].firstMatch
        if skip.exists { skip.tap(); sleep(1) }
        let b = app.buttons[label].firstMatch
        if !b.waitForExistence(timeout: 12) {
            capture(app, "08-fail")
            XCTFail("missing \(label)")
            return
        }
        b.tap()
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        capture(app.screenshot(), name)
    }

    private func capture(_ screenshot: XCUIScreenshot, _ name: String) {
        let shot = XCTAttachment(screenshot: screenshot)
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
}
