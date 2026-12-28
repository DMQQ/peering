import ApplicationServices

extension ApplicationWindows {
    /// Whether the app has a New Window item in its menus and took the press.
    func pressNewWindowMenuItem() -> Bool {
        guard let bar = Accessibility.application(pid).attribute(kAXMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID()
        else { return false }
        // The type id was checked above; a CF type cannot be cast conditionally.
        for topItem in Self.children(of: bar as! AXUIElement) {
            for menu in Self.children(of: topItem) {
                for item in Self.children(of: menu) where Self.title(of: item).hasPrefix("New Window") && Self.isEnabled(item) {
                    // An item with a submenu (Terminal's profiles) is pressed through its first entry.
                    let first = Self.children(of: item).first.flatMap { Self.children(of: $0).first(where: Self.isEnabled) }
                    return AXUIElementPerformAction(first ?? item, kAXPressAction as CFString) == .success
                }
            }
        }
        return false
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        element.attribute(kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private static func title(of element: AXUIElement) -> String {
        element.attribute(kAXTitleAttribute) as? String ?? ""
    }

    private static func isEnabled(_ element: AXUIElement) -> Bool {
        element.attribute(kAXEnabledAttribute) as? Bool ?? true
    }
}
