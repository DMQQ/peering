/// Lays the dock's controls out in pages that each hold one group, so a page never has the Esc key beside Trackpad.
public enum DockPaging {
    public struct Page<Item: Hashable>: Equatable {
        public let group: Int
        public let items: [Item]
        /// The first page of a group after the first one shown: where a thin divider is drawn.
        public let startsGroup: Bool
    }

    /// `excluding` is dropped before the groups are cut, and a group left empty makes no page.
    public static func pages<Item: Hashable>(of groups: [[Item]], capacity: Int, excluding: Set<Item> = []) -> [Page<Item>] {
        let size = max(capacity, 1)
        var pages: [Page<Item>] = []
        for (group, members) in groups.enumerated() {
            let kept = members.filter { !excluding.contains($0) }
            for (index, start) in stride(from: 0, to: kept.count, by: size).enumerated() {
                pages.append(Page(
                    group: group,
                    items: Array(kept[start ..< min(start + size, kept.count)]),
                    startsGroup: index == 0 && !pages.isEmpty
                ))
            }
        }
        return pages
    }
}
