import SwiftUI

/// One button of the trackpad's dock, shared by the bottom dock and the side rail used in landscape.
struct RemoteDockItem: Identifiable {
    let id: String
    let icon: String
    let label: String
    var spokenLabel: String?
    var panel: RemoteDockPanel?
    /// Shown as selected without opening a panel, such as a file browser standing in for a shell.
    var isOn = false
    /// The button the arrows stand on.
    var arrowPad: ArrowPad?
    let action: () -> Void

    private static let keys: [RemoteDockKey] = [.escape, .tab, .delete]

    static func all(desktops: (count: Int, current: Int?)?, arrows: ArrowPad, actions: RemoteDockControlActions) -> [RemoteDockItem] {
        let desktopTitle = desktops?.current.map { String(localized: "Desktop \($0)") } ?? String(localized: "Desktops")
        let controls = [
            RemoteDockItem(id: "keyboard", icon: "keyboard", label: String(localized: "Keyboard"), action: actions.onKeyboard),
            RemoteDockItem(id: "desktops", icon: "square.split.2x1", label: desktopTitle, panel: .desktops, action: actions.onDesktops),
            RemoteDockItem(id: "apps", icon: "rectangle.on.rectangle", label: String(localized: "Apps"), panel: .apps, action: actions.onApps),
            RemoteDockItem(id: "shortcuts", icon: "command", label: String(localized: "Shortcuts"), panel: .shortcuts, action: actions.onShortcuts),
            RemoteDockItem(id: "arrows", icon: ArrowPad.symbol, label: ArrowPad.title, isOn: arrows.isOpen, arrowPad: arrows, action: actions.onArrows),
        ]
        let keyItems = keys.map { key in
            RemoteDockItem(id: "key-\(key.keyCode)", icon: key.symbol, label: key.shortName, spokenLabel: key.label) { actions.onKey(key) }
        }
        return controls + keyItems
    }
}
