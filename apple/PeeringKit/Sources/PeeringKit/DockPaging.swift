/// Lays the dock's controls out as groups that sit in one row, so Esc never lands beside Trackpad.
public enum DockPaging {
    /// `excluding` is dropped first, and a group left empty is dropped with it.
    public static func groups<Item: Hashable>(of groups: [[Item]], excluding: Set<Item> = []) -> [[Item]] {
        groups.map { $0.filter { !excluding.contains($0) } }.filter { !$0.isEmpty }
    }
}
