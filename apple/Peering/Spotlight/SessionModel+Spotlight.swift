import PeeringKit
import RemoteCore
import SwiftUI

extension SessionModel {
    /// Everything that can be found without asking the Mac.
    var spotlightEntries: [SpotlightEntry] {
        appEntries + windowEntries + peeringEntries + actionEntries
    }

    var fileEntries: [SpotlightEntry] {
        (activeSession?.fileSearch?.matches ?? []).map { match in
            SpotlightEntry(
                "file:\(match.path)", .files, (match.path as NSString).lastPathComponent,
                subtitle: (match.path as NSString).deletingLastPathComponent,
                symbol: match.isDirectory ? "folder" : "doc", action: .file(match)
            )
        }
    }

    private var appEntries: [SpotlightEntry] {
        guard let catalog else { return [] }
        let running = catalog.applications.compactMap { app -> SpotlightEntry? in
            guard let bundle = app.bundleIdentifier else { return nil }
            return SpotlightEntry("app:\(bundle)", .apps, app.title, subtitle: String(localized: "Running"), symbol: "app", iconPNGData: app.iconPNGData, action: .raise(app))
        }
        let listed = Set(running.map(\.id))
        let installed = catalog.installedApplications.filter { !listed.contains("app:\($0.bundleIdentifier)") }.map { app in
            SpotlightEntry("app:\(app.bundleIdentifier)", .apps, app.title, symbol: "app", iconPNGData: app.iconPNGData, action: .launch(app))
        }
        return running + installed
    }

    private var windowEntries: [SpotlightEntry] {
        guard let catalog else { return [] }
        let windows = catalog.windows.map { window in
            SpotlightEntry(window.id, .windows, window.title, subtitle: window.subtitle, symbol: "macwindow", iconPNGData: window.iconPNGData, action: .show(window))
        }
        let displays = catalog.displays.map { display in
            SpotlightEntry(display.id, .windows, display.title, symbol: "display", action: .show(display))
        }
        let desktops = (catalog.spaceInfo?.displays ?? []).flatMap { space in
            space.count > 1 ? (1...space.count).map { index in
                SpotlightEntry("space:\(space.displayID):\(index)", .windows, String(localized: "Desktop \(index)"), symbol: "rectangle.on.rectangle", action: .desktop(display: space.displayID, index: index))
            } : []
        }
        return windows + displays + desktops
    }

    private var peeringEntries: [SpotlightEntry] {
        let chats = agentSessions.map { chat in
            SpotlightEntry("chat:\(chat.id)", .peering, chat.title, subtitle: (chat.directory as NSString).lastPathComponent, symbol: "sparkles", action: .open(.chat(chat.id)))
        }
        let shells = terminals.map { terminal in
            SpotlightEntry("terminal:\(terminal.id)", .peering, terminal.name, symbol: "terminal", action: .open(.terminal(terminal.id)))
        }
        return chats + shells
    }

    private var actionEntries: [SpotlightEntry] {
        let isWindows = hostPlatform == .windows
        var entries = SuggestedActionCatalog.general.filter { !(isWindows && $0.id == "general.missioncontrol") }.map { action in
            if action.id == "general.quit" {
                return SpotlightEntry("action:\(action.id)", .actions, action.title, symbol: action.symbol, action: .quit)
            }
            return SpotlightEntry("action:\(action.id)", .actions, action.title, symbol: action.symbol, action: .press(keyCode: action.keyCode, modifiers: action.modifiers))
        }
        if let macro = Macro.defaults(for: hostPlatform).first(where: { $0.id == (hostPlatform == .mac ? "spotlight" : "start") }) {
            let title = hostPlatform == .mac ? String(localized: "Mac Spotlight") : String(localized: "Start")
            entries.append(SpotlightEntry("action:mac-spotlight", .actions, title, symbol: "magnifyingglass", action: .macro(macro)))
        }
        entries.append(SpotlightEntry("action:lock", .actions, String(localized: "Lock Mac"), symbol: "lock", action: .lock))
        return entries
    }

    /// Ask before performing: what is waited for depends on what is on screen now. `nil` for a pick that shows at once.
    func openingNote(for entry: SpotlightEntry) -> OpeningNote? {
        // A pick that will ask which window has nothing to wait for yet.
        let bundle: String? = switch entry.action {
        case .raise(let app): app.bundleIdentifier
        case .launch(let app): app.bundleIdentifier
        default: nil
        }
        if let bundle, catalog?.offersWindowChoice(application: bundle) == true { return nil }
        let waitsFor: SearchOpening
        switch entry.action {
        case .raise(let app): waitsFor = app.bundleIdentifier.map { .application($0) } ?? .source(app.id)
        case .launch(let app): waitsFor = .application(app.bundleIdentifier)
        case .show(let source): waitsFor = .source(source.id)
        default: return nil
        }
        return OpeningNote(title: entry.item.title, icon: entry.iconPNGData, waitsFor: waitsFor)
    }

    /// A file is the panel's to show, so it is not performed here.
    func perform(_ action: SpotlightEntry.Action) {
        switch action {
        // The dock's own route, running or not: only an open that is waited for tells this end which window it is then shown.
        case .raise(let app):
            if let bundle = app.bundleIdentifier {
                if !asksWhichWindow(of: bundle) { openApplication(bundle) }
            } else { selectSource(app) }
        case .launch(let app):
            if !asksWhichWindow(of: app.bundleIdentifier) { openApplication(app.bundleIdentifier) }
        case .show(let source): selectSource(source)
        case .desktop(let display, let index): showDesktop(display: display, index: index)
        case .open(let target): InAppBanner.shared.openRequest = target
        case .press(let keyCode, let modifiers): press(keyCode: keyCode, modifiers: modifiers)
        case .macro(let macro): run(macro)
        case .lock: lockMac()
        case .quit: destructiveRequest = .quitFrontmost
        case .file: break
        }
    }
}
