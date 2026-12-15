import Foundation

/// Which transcript rows are open. A plain reference the chat screen keeps without observing it: the open set used to be screen state, so opening one Thinking tile rebuilt every row of the list. Each row keeps its own open flag and writes it here only so a row that scrolls away and back remembers it.
@MainActor
final class ExpansionMemory {
    private var open: Set<UUID>

    init(open: Set<UUID> = []) {
        self.open = open
    }

    func contains(_ id: UUID) -> Bool {
        open.contains(id)
    }

    func set(_ id: UUID, open isOpen: Bool) {
        if isOpen { open.insert(id) } else { open.remove(id) }
    }
}
