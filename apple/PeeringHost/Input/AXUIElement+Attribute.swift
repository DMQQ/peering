import ApplicationServices

extension AXUIElement {
    func attribute(_ name: String) -> AnyObject? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success else { return nil }
        return value
    }

    /// The elements of one role under this one, in the order the tree lists them, a few levels deep.
    func descendants(role: String, depth: Int = 6) -> [AXUIElement] {
        guard depth > 0, let children = attribute(kAXChildrenAttribute) as? [AXUIElement] else { return [] }
        return children.flatMap { child -> [AXUIElement] in
            let own = child.attribute(kAXRoleAttribute) as? String == role ? [child] : []
            return own + child.descendants(role: role, depth: depth - 1)
        }
    }
}
