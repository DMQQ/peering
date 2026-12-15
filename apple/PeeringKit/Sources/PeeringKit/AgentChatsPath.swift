/// Keeps the Chats grid under an open chat, so going back from a chat lands on the grid of cards it shrinks into.
public enum AgentChatsPath {
    /// `proposed` with the grid slipped under a chat that was just pushed, when there is more than one chat to choose between and the grid is not already there.
    public static func insertingGrid<Step: Equatable>(
        into proposed: [Step],
        from current: [Step],
        grid: Step,
        isChat: (Step) -> Bool,
        openChats: Int
    ) -> [Step] {
        guard openChats > 1,
              proposed.count == current.count + 1,
              proposed.starts(with: current),
              let top = proposed.last, isChat(top),
              proposed.dropLast().last != grid
        else { return proposed }
        return proposed.dropLast() + [grid, top]
    }
}
