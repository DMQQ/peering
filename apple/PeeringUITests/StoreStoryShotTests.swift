import XCTest

/// The screens of the App Store set that tells one story (marketing/appstore/frame_story.py): a different everyday task on the Mac for each.
final class StoreStoryShotTests: XCTestCase {
    private let language = ProcessInfo.processInfo.environment["PEERING_STORE_LANGUAGE"] ?? "en"
    private let locale = ProcessInfo.processInfo.environment["PEERING_STORE_LOCALE"] ?? "en_US"
    @MainActor private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private lazy var catalog = readCatalog()

    /// Set by marketing/appstore/capture_story.py; anywhere else these have nothing to photograph.
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PEERING_STORE_CAPTURE"] == "1", "Run by the App Store capture scripts only")
        continueAfterFailure = false
    }

    @MainActor
    func testHero() throws {
        let app = isPad ? launch(desktop: "studio") : launch(desktop: "cutting", app: "Cutter")
        // The first launch after an install can still be showing the tour.
        XCTAssertTrue(app.buttons[label("Keyboard")].waitForExistence(timeout: 20), "the session never opened")
        closeOpenPanel(app)
        capture("hero")
    }

    @MainActor
    func testTrackpad() throws {
        let app = launch(desktop: "album", app: "Music", pointer: "0.6,0.757")
        if !app.buttons[label("Dragging")].exists { try tapTool(app, "Trackpad") }
        capture("trackpad")
    }

    @MainActor
    func testKeyboard() throws {
        let app = isPad ? launch(desktop: "writing") : launch(desktop: "recipe", app: "Notes")
        closeOpenPanel(app)
        try tap(app, "Keyboard")
        // A new simulator covers the keys with a tip the first time.
        if app.buttons[label("Continue")].exists { app.buttons[label("Continue")].tap(); sleep(2) }
        capture("keyboard")
        if !isPad { try tap(app, "Hide keyboard") }
    }

    @MainActor
    func testShortcuts() throws {
        let app = isPad ? launch(desktop: "planning") : launch(desktop: "spending", app: "Sheets")
        closeOpenPanel(app)
        try tapTool(app, "Shortcuts")
        capture("shortcuts")
        try tapTool(app, "Shortcuts")
    }

    @MainActor
    func testLandscape() throws {
        let app = launch(desktop: "studio")
        closeOpenPanel(app)
        XCUIDevice.shared.orientation = .landscapeLeft
        // Turned back only once the app is gone, or the next test opens in the middle of the turn.
        defer { app.terminate(); XCUIDevice.shared.orientation = .portrait; sleep(3) }
        sleep(8)
        capture("landscape")
    }

    @MainActor
    func testFiles() throws {
        let app = launch(desktop: "studio", arguments: ["-Peering.seedStoreFiles", "1"])
        // An iPad shows two columns: a chat open beside the files, where there would be an empty one.
        if isPad { openHub(app, tab: "Agents"); openChat(app); tapTab(app, "Files") } else { openHub(app, tab: "Files") }
        capture("files")
    }

    /// The approval reaches the Lock Screen as the chat's Live Activity, so the phone is locked on a waiting chat.
    @MainActor
    func testAgent() throws {
        let app = launch(desktop: "studio")
        openHub(app, tab: "Agents")
        openChat(app)
        capture("chat")
        XCUIDevice.shared.press(.home); sleep(3)
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton")); sleep(2)
        XCUIDevice.shared.press(.home); sleep(5)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons.matching(NSPredicate(format: "label IN %@", allowWords)).firstMatch
        if allow.waitForExistence(timeout: 3) { allow.tap(); sleep(3) }
        capture("lock")
    }

    @MainActor
    private func launch(desktop: String, app: String = "Display", pointer: String = "2,2", arguments: [String] = []) -> XCUIApplication {
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft; sleep(2) }
        let demo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../marketing/appstore/demo/story").standardized
        let picture = demo.appendingPathComponent("desktops/\(language)/\(desktop).png").path
        XCTAssertTrue(FileManager.default.fileExists(atPath: picture), "run demo/story/desktops.py first: no \(picture)")
        let extra = ["-Peering.seedPicture", picture, "-Peering.seedMacName", "Studio", "-Peering.seedPointer", pointer,
                     "-Peering.seedStoreMac", demo.appendingPathComponent("mac").path, "-Peering.seedStoreApp", app,
                     "-Peering.seedStoreWords", demo.appendingPathComponent("words.json").path, "-Peering.seedStoreLanguage", language] + arguments
        let app = SeededAgentChat.launch(scenario: "tripPhotos", language: language, locale: locale, extraArguments: extra)
        // The seeded picture and pointer settle a few seconds after the session opens, longer on a busy Mac.
        sleep(10)
        // The dock stays on the page an earlier test left it.
        for _ in 0..<3 where !isPad && (app.buttons[label("Clipboard")].isHittable || app.buttons[label("Shortcuts")].isHittable) { swipeDock(app, right: true) }
        return app
    }

    /// The system's own prompt for Live Activities, in every language of the set.
    private let allowWords = ["Allow", "Always Allow", "Erlauben", "Immer erlauben", "Permitir", "Permitir siempre", "Permitir Sempre", "Autoriser", "Toujours autoriser",
                              "Consenti", "Consenti sempre", "Разрешить", "Разрешать всегда", "許可", "常に許可", "허용", "항상 허용", "允许", "始终允许"]

    /// The app's own word for a control, in the language being captured.
    private func label(_ english: String) -> String { catalog[english] ?? english }

    private func readCatalog() -> [String: String] {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../Peering/Localizable.xcstrings").standardized
        guard language != "en", let data = try? Data(contentsOf: file),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let strings = root["strings"] as? [String: [String: Any]] else { return [:] }
        return strings.compactMapValues { entry in
            let translation = (entry["localizations"] as? [String: [String: Any]])?[language]
            return (translation?["stringUnit"] as? [String: String])?["value"]
        }
    }

    @MainActor
    private func openHub(_ app: XCUIApplication, tab: String) {
        let starting = { (key: String) in app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", self.label(key))).firstMatch }
        let tile = starting("Agents, files and terminals"), terminals = app.buttons[label("Open Mac terminals")]
        // A simulator that has just started takes its time over the first launch.
        if !tile.waitForExistence(timeout: 8), !terminals.exists { app.terminate(); app.launch(); sleep(10) }
        (tile.exists ? tile : terminals).tap()
        sleep(3)
        tapTab(app, tab)
    }

    /// The strip shows two tabs at a time.
    @MainActor
    private func tapTab(_ app: XCUIApplication, _ tab: String) {
        let starting = { (key: String) in app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", self.label(key))).firstMatch }
        let wanted = starting(tab)
        for _ in 0..<3 where !wanted.isHittable { starting("Terminals").swipeLeft() }
        wanted.tap()
        sleep(3)
    }

    @MainActor
    private func closeTip(_ app: XCUIApplication) {
        if app.buttons[label("Got it")].waitForExistence(timeout: 3) { app.buttons[label("Got it")].tap(); sleep(2) }
    }

    @MainActor
    private func openChat(_ app: XCUIApplication) {
        closeTip(app)
        app.buttons.matching(identifier: "chat-row").firstMatch.tap(); sleep(4)
        // The sheet dims the chat behind it; swiped away, the chat still asks on its own row.
        let sheetTop = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: isPad ? 0.77 : 0.735))
        sheetTop.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        sleep(3)
    }

    /// The dock's tools are a page after the Mac's apps.
    @MainActor
    private func tapTool(_ app: XCUIApplication, _ name: String) throws {
        for _ in 0..<3 where !app.buttons[self.label(name)].firstMatch.isHittable { swipeDock(app, right: false) }
        try tap(app, name)
    }

    @MainActor
    private func swipeDock(_ app: XCUIApplication, right: Bool) {
        // An iPad has a rail down its right side instead.
        let place = { (along: Double) in app.coordinate(withNormalizedOffset: self.isPad ? CGVector(dx: 0.975, dy: along) : CGVector(dx: along, dy: 0.93)) }
        place(right ? 0.2 : 0.8).press(forDuration: 0.05, thenDragTo: place(right ? 0.8 : 0.2))
        sleep(2)
    }

    /// The dock reopens the panel it was left with.
    @MainActor
    private func closeOpenPanel(_ app: XCUIApplication) {
        if app.buttons[label("Dragging")].exists { try? tapTool(app, "Trackpad"); swipeDock(app, right: true) }
    }

    @MainActor
    private func tap(_ app: XCUIApplication, _ name: String) throws {
        let button = app.buttons[label(name)].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 12), "missing \(name)")
        button.tap()
        sleep(3)
    }

    private func capture(_ name: String) {
        // `app.screenshot()` transposes a sideways device and clips it.
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "story-\(name)"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
