import PeeringKit
import RemoteCore
import SwiftUI

/// Something that can be done to an app, the same wherever its menu is shown.
struct AppAction: Identifiable {
    let title: String
    let symbol: String
    var isDestructive = false
    let perform: @MainActor () -> Void

    var id: String { title }
}

/// What can lose work on the Mac, and so is asked about first from every place that offers it.
enum DestructiveRequest: Equatable {
    case quitFrontmost
    case quitApplication(bundleIdentifier: String, name: String)
    case closeWindows([UInt32], appName: String)
}

extension SessionModel {
    func appActions(bundleIdentifier: String, name: String, isRunning: Bool) -> [AppAction] {
        let hello = activeSession?.wire?.serverHello
        let windowIDs = (catalog?.windows ?? []).compactMap { window -> UInt32? in
            guard window.bundleIdentifier == bundleIdentifier, case .window(let id) = window.source else { return nil }
            return id
        }
        var actions: [AppAction] = []
        if hello?.raisesApplications == true, isRunning {
            actions.append(AppAction(title: String(localized: "Bring up"), symbol: "arrow.up.forward.square") { [weak self] in
                self?.raiseOnMac(bundleIdentifier)
            })
        }
        actions.append(AppAction(title: String(localized: "Open"), symbol: "arrow.up.forward.app") { [weak self] in
            self?.openApplication(bundleIdentifier)
        })
        actions.append(AppAction(title: String(localized: "New window"), symbol: "plus.rectangle.on.rectangle") { [weak self] in
            self?.send(.openNewWindow(bundleIdentifier: bundleIdentifier))
        })
        if !windowIDs.isEmpty {
            actions.append(AppAction(title: String(localized: "Close all windows"), symbol: "xmark.rectangle", isDestructive: true) { [weak self] in
                self?.destructiveRequest = .closeWindows(windowIDs, appName: name)
            })
        }
        if isRunning, hello?.quitsApplications == true {
            actions.append(AppAction(title: String(localized: "Quit app"), symbol: "xmark.octagon", isDestructive: true) { [weak self] in
                self?.destructiveRequest = .quitApplication(bundleIdentifier: bundleIdentifier, name: name)
            })
        }
        return actions
    }

    /// Raised on the Mac and seen on its screen: a phone showing one window or app goes back to the whole display first.
    private func raiseOnMac(_ bundleIdentifier: String) {
        if catalog?.displays.contains(where: { $0.id == activeSourceID }) != true { showMainDisplay() }
        send(.raiseApplication(bundleIdentifier: bundleIdentifier, windowID: nil))
    }

    func perform(_ request: DestructiveRequest) {
        switch request {
        case .quitFrontmost:
            if hostPlatform == .windows {
                press(keyCode: MacKeyCode.f4, modifiers: [.option])
            } else {
                press(keyCode: MacKeyCode.q, modifiers: [.command])
            }
        case .quitApplication(let bundleIdentifier, _):
            send(.quitApplication(bundleIdentifier: bundleIdentifier))
        case .closeWindows(let windowIDs, _):
            for id in windowIDs { closeWindow(id) }
        }
    }
}
