import Foundation
import RemoteCore

/// How a folder listing is ordered and narrowed on the phone. Folders stay above files whatever the order, as Finder keeps them, and the default hands back the Mac's own order untouched.
public struct FolderArrangement: Equatable, Sendable {
    public enum Order: String, CaseIterable, Sendable {
        case name, modified, size, kind
    }

    public static let largeThreshold: Int64 = 100 * 1_000_000

    public var order: Order = .name
    public var descending = false
    public var modifiedToday = false
    public var largeOnly = false

    public init() {}

    public var isDefault: Bool { self == FolderArrangement() }
    public var isNarrowing: Bool { modifiedToday || largeOnly }

    /// Whether `entry` passes the chips. A folder has no size of its own, so the size chip leaves folders out rather than showing them as empty.
    public func admits(_ entry: RemoteDirectoryEntry, now: Date, calendar: Calendar = .current) -> Bool {
        if modifiedToday {
            guard let modified = entry.modified, calendar.isDate(modified, inSameDayAs: now) else { return false }
        }
        if largeOnly, entry.isDirectory || entry.size < Self.largeThreshold { return false }
        return true
    }

    public func apply(to entries: [RemoteDirectoryEntry], now: Date = .now, calendar: Calendar = .current) -> [RemoteDirectoryEntry] {
        let kept = isNarrowing ? entries.filter { admits($0, now: now, calendar: calendar) } : entries
        guard order != .name || descending else { return kept }
        let folders = kept.filter(\.isDirectory)
        let files = kept.filter { !$0.isDirectory }
        return sorted(folders, foldersOnly: true) + sorted(files, foldersOnly: false)
    }

    private func sorted(_ group: [RemoteDirectoryEntry], foldersOnly: Bool) -> [RemoteDirectoryEntry] {
        // A folder's size is zero, so ordering folders by it would scramble them: they fall back to their name.
        let key = foldersOnly && order == .size ? Order.name : order
        let ascending = group.sorted { first, second in
            switch key {
            case .name: return Self.nameOrder(first, second)
            case .modified:
                switch (first.modified, second.modified) {
                case let (one?, other?) where one != other: return one < other
                case (nil, _?): return false
                case (_?, nil): return true
                default: return Self.nameOrder(first, second)
                }
            case .size: return first.size != second.size ? first.size < second.size : Self.nameOrder(first, second)
            case .kind:
                let one = (first.name as NSString).pathExtension.lowercased()
                let other = (second.name as NSString).pathExtension.lowercased()
                return one != other ? one < other : Self.nameOrder(first, second)
            }
        }
        // Newest, largest and Z first on the way down, with entries that have no date still last.
        guard descending else { return ascending }
        if key == .modified {
            let dated = ascending.filter { $0.modified != nil }
            return dated.reversed() + ascending.filter { $0.modified == nil }
        }
        return ascending.reversed()
    }

    private static func nameOrder(_ first: RemoteDirectoryEntry, _ second: RemoteDirectoryEntry) -> Bool {
        first.name.localizedStandardCompare(second.name) == .orderedAscending
    }
}
