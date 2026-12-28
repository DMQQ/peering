import ApplicationServices

extension AXUIElement {
    var isEditable: Bool { editability ?? false }

    /// Whether the element takes typing, or nil when its app did not answer in time.
    var editability: Bool? {
        var role: CFTypeRef?
        let roleResult = AXUIElementCopyAttributeValue(self, kAXRoleAttribute as CFString, &role)
        if roleResult == .cannotComplete { return nil }
        if roleResult == .success, let role = role as? String,
           [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role) {
            return true
        }
        var ancestor: CFTypeRef?
        let ancestorResult = AXUIElementCopyAttributeValue(self, "AXEditableAncestor" as CFString, &ancestor)
        if ancestorResult == .cannotComplete { return nil }
        return ancestorResult == .success && ancestor != nil
    }

    var processID: pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(self, &pid) == .success ? pid : nil
    }
}
