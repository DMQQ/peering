/// Splits the dock's controls into pages that are all about as full as each other, so no page is mostly empty.
public enum DockPaging {
    /// Order is kept, no page holds more than `size`, and no two pages differ by more than one.
    public static func pages<Item>(of items: [Item], size: Int) -> [[Item]] {
        guard !items.isEmpty, size > 0 else { return [] }
        let count = (items.count + size - 1) / size
        var start = 0
        return (0..<count).map { page in
            let length = items.count / count + (page < items.count % count ? 1 : 0)
            defer { start += length }
            return Array(items[start..<start + length])
        }
    }
}
